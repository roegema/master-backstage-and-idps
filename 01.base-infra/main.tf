resource "kubernetes_namespace_v1" "ingress_nginx" {
  metadata {
    name = var.ns_nginx
  }
}

resource "helm_release" "ingress_nginx" {
  name       = "ingress-nginx"
  namespace  = kubernetes_namespace_v1.ingress_nginx.metadata[0].name
  repository = "https://kubernetes.github.io/ingress-nginx"
  chart      = "ingress-nginx"
  wait       = true
  timeout    = 300

  # Settings for a kind cluster: bind to host ports 80/443 on the control-plane node.
  values = [yamlencode({
    controller = {
      hostPort       = { enabled = true }
      publishService = { enabled = false }
      service        = { type = "NodePort" }
      nodeSelector   = { "ingress-ready" = "true" }
      tolerations = [{
        key      = "node-role.kubernetes.io/control-plane"
        operator = "Equal"
        effect   = "NoSchedule"
      }]
    }
  })]
}

resource "kubernetes_namespace_v1" "cert_manager" {
  metadata {
    name = var.ns_cert_manager
  }
}

resource "helm_release" "cert_manager" {
  name       = "cert-manager"
  namespace  = kubernetes_namespace_v1.cert_manager.metadata[0].name
  repository = "https://charts.jetstack.io"
  chart      = "cert-manager"
  version    = var.cert_manager_version
  wait       = true
  timeout    = 300

  set {
    name  = "crds.enabled"
    value = "true"
  }
}

resource "kubernetes_namespace_v1" "ars" {
  metadata {
    name = var.ns_ars
  }
}

resource "helm_release" "actions_runner_controller" {
  count      = var.keep_legacy_runner ? 1 : 0
  name       = "actions-runner-controller"
  namespace  = kubernetes_namespace_v1.ars.metadata[0].name
  repository = "https://actions-runner-controller.github.io/actions-runner-controller"
  chart      = "actions-runner-controller"
  wait       = true
  timeout    = 300

  set {
    name  = "authSecret.create"
    value = "true"
  }

  set_sensitive {
    name  = "authSecret.github_token"
    value = var.github_token
  }

  depends_on = [helm_release.cert_manager]
}

resource "kubectl_manifest" "self_hosted_runners" {
  count = var.keep_legacy_runner ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "actions.summerwind.dev/v1alpha1"
    kind       = "RunnerDeployment"
    metadata = {
      name      = "self-hosted-runners"
      namespace = kubernetes_namespace_v1.ars.metadata[0].name
    }
    spec = {
      replicas = 1
      template = {
        spec = {
          repository = "${var.github_user}/${var.app_repo_name}"
          image      = "${var.docker_user}/${var.legacy_runner_image}"
          env = [
            {
              name  = "DISABLE_RUNNER_UPDATE"
              value = "false"
            }
          ]
        }
      }
    }
  })

  depends_on = [helm_release.actions_runner_controller]
}

resource "kubernetes_namespace_v1" "arc_runners" {
  metadata {
    name = var.ns_arc_runners
  }
}

resource "helm_release" "arc_controller" {
  name       = "arc"
  namespace  = kubernetes_namespace_v1.ars.metadata[0].name
  repository = "oci://ghcr.io/actions/actions-runner-controller-charts"
  chart      = "gha-runner-scale-set-controller"
  version    = var.arc_version
  wait       = true
  timeout    = 300
}

resource "kubernetes_secret_v1" "arc_github" {
  metadata {
    name      = "arc-github"
    namespace = kubernetes_namespace_v1.arc_runners.metadata[0].name
  }

  data = {
    github_token = var.github_token
  }
}

locals {
  runner_scale_sets = {
    python = {
      github_config_url = "https://github.com/${var.github_user}/${var.app_repo_name}"
      image             = "${var.docker_user}/${var.runner_image}"
      docker_dind_image = "docker:29.10.2-dind"
      github_secret     = kubernetes_secret_v1.arc_github.metadata[0].name
      min_runners       = 1
      max_runners       = 1
    }
  }
}

resource "helm_release" "runner_scale_set" {
  for_each = local.runner_scale_sets

  name       = each.key
  namespace  = kubernetes_namespace_v1.arc_runners.metadata[0].name
  repository = "oci://ghcr.io/actions/actions-runner-controller-charts"
  chart      = "gha-runner-scale-set"
  version    = var.arc_version
  wait       = true
  timeout    = 300

  values = [yamlencode({
    githubConfigUrl    = each.value.github_config_url
    githubConfigSecret = each.value.github_secret
    minRunners         = each.value.min_runners
    maxRunners         = each.value.max_runners
    controllerServiceAccount = {
      namespace = kubernetes_namespace_v1.ars.metadata[0].name
      name      = "arc-gha-rs-controller"
    }
    template = {
      spec = {
        initContainers = [{
          name    = "init-dind-externals"
          image   = each.value.image
          command = ["cp"]
          args    = ["-r", "/home/runner/externals/.", "/home/runner/tmpDir/"]
          volumeMounts = [{
            name      = "dind-externals"
            mountPath = "/home/runner/tmpDir"
          }]
          }, {
          name  = "dind"
          image = each.value.docker_dind_image
          args  = ["dockerd", "--host=unix:///var/run/docker.sock", "--group=$(DOCKER_GROUP_GID)"]
          env = [{
            name  = "DOCKER_GROUP_GID"
            value = "123"
          }]
          securityContext = {
            privileged = true
          }
          restartPolicy = "Always"
          startupProbe = {
            exec = {
              command = ["docker", "info"]
            }
            initialDelaySeconds = 0
            failureThreshold    = 24
            periodSeconds       = 5
          }
          volumeMounts = [{
            name      = "work"
            mountPath = "/home/runner/_work"
            }, {
            name      = "dind-sock"
            mountPath = "/var/run"
            }, {
            name      = "dind-externals"
            mountPath = "/home/runner/externals"
          }]
        }]
        containers = [{
          name            = "runner"
          image           = each.value.image
          imagePullPolicy = "IfNotPresent"
          command         = ["/home/runner/run.sh"]
          env = [{
            name  = "DOCKER_HOST"
            value = "unix:///var/run/docker.sock"
            }, {
            name  = "RUNNER_WAIT_FOR_DOCKER_IN_SECONDS"
            value = "120"
          }]
          volumeMounts = [{
            name      = "work"
            mountPath = "/home/runner/_work"
            }, {
            name      = "dind-sock"
            mountPath = "/var/run"
          }]
        }]
        volumes = [{
          name     = "work"
          emptyDir = {}
          }, {
          name     = "dind-sock"
          emptyDir = {}
          }, {
          name     = "dind-externals"
          emptyDir = {}
        }]
      }
    }
  })]

  depends_on = [helm_release.arc_controller]
}
