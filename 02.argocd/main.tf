resource "kubernetes_namespace_v1" "argocd" {
  metadata {
    name = var.ns_argocd
  }
}

resource "kubernetes_namespace_v1" "python" {
  metadata {
    name = var.ns_python
  }
}

resource "helm_release" "argocd" {
  name       = "argocd"
  namespace  = kubernetes_namespace_v1.argocd.metadata[0].name
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  wait       = true
  timeout    = 300

  # TLS is terminated at the ingress, so ArgoCD serves plain HTTP.
  values = [yamlencode({
    configs = {
      params = {
        "server.insecure" = "true"
      }
    }
    server = {
      ingress = {
        enabled          = true
        ingressClassName = "nginx"
        hostname         = var.argocd_host
        extraTls = [{
          hosts      = [var.argocd_host]
          secretName = "local-dev-tls"
        }]
      }
    }
  })]
}

resource "kubernetes_secret_v1" "app_repo" {
  metadata {
    name      = "${var.app_repo_name}-repo"
    namespace = kubernetes_namespace_v1.argocd.metadata[0].name
    labels = {
      "argocd.argoproj.io/secret-type" = "repository"
    }
  }

  data = {
    type = "git"
    url  = "https://github.com/${var.github_user}/${var.app_repo_name}.git"
  }
}

resource "kubectl_manifest" "python_app" {
  yaml_body = yamlencode({
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name      = var.app_repo_name
      namespace = kubernetes_namespace_v1.argocd.metadata[0].name
    }
    spec = {
      project = "default"
      source = {
        repoURL        = "https://github.com/${var.github_user}/${var.app_repo_name}.git"
        path           = "charts/python-app"
        targetRevision = "main"
      }
      destination = {
        server    = "https://kubernetes.default.svc"
        namespace = kubernetes_namespace_v1.python.metadata[0].name
      }
      syncPolicy = {
        automated = {
          prune    = true
          selfHeal = true
        }
      }
    }
  })

  depends_on = [helm_release.argocd, kubernetes_secret_v1.app_repo]
}
