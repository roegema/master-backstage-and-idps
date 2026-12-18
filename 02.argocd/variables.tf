variable "kube_context" {
  description = "Kubeconfig context to deploy to"
  type        = string
}

variable "github_user" {
  description = "GitHub user that owns the python-app repository"
  type        = string
}

variable "app_repo_name" {
  description = "Name of the python-app GitHub repository"
  type        = string
}

variable "ns_argocd" {
  description = "Namespace for ArgoCD"
  type        = string
}

variable "ns_python" {
  description = "Namespace the python-app is deployed to"
  type        = string
}

variable "argocd_host" {
  description = "Hostname for the ArgoCD ingress"
  type        = string
}
