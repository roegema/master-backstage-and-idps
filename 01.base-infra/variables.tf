variable "kube_context" {
  description = "Kubeconfig context to deploy to"
  type        = string
}

variable "github_user" {
  description = "GitHub user that owns the python-app repository and runner image"
  type        = string
}

variable "github_token" {
  description = "GitHub token used by the actions-runner-controller"
  type        = string
  sensitive   = true
}

variable "ns_nginx" {
  description = "Namespace for ingress-nginx"
  type        = string
}

variable "ns_cert_manager" {
  description = "Namespace for cert-manager"
  type        = string
}

variable "ns_ars" {
  description = "Namespace for actions-runner-controller and the self-hosted runners"
  type        = string
}

variable "cert_manager_version" {
  description = "cert-manager Helm chart version"
  type        = string
}

variable "app_repo_name" {
  description = "Name of the python-app GitHub repository"
  type        = string
}

variable "runner_image" {
  description = "Image name and tag for the self-hosted runners, without the Docker Hub user (set from ACTIONS_RUNNER_IMAGE in config.sh)"
  type        = string
}

variable "docker_user" {
  description = "Docker Hub user or namespace that owns the runner image (DOCKER_USER in config.sh)"
  type        = string
}
