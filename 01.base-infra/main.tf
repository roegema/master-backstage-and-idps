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
          image      = "${var.docker_user}/${var.runner_image}"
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
