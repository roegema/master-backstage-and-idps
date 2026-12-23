variable "kube_context" {
  description = "Kubeconfig context to deploy to"
  type        = string
}

variable "github_user" {
  description = "GitHub user that owns the python-app repository"
  type        = string
}

variable "github_token" {
  description = "GitHub token used to register runners"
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
  description = "Namespace for the ARC controllers and legacy runners"
  type        = string
}

variable "ns_arc_runners" {
  description = "Namespace for runner scale sets"
  type        = string
}

variable "cert_manager_version" {
  description = "cert-manager Helm chart version"
  type        = string
}

variable "arc_version" {
  description = "Version of both ARC scale set Helm charts"
  type        = string
}

variable "keep_legacy_runner" {
  description = "Keep the legacy controller and runner during migration"
  type        = bool
}

variable "app_repo_name" {
  description = "Name of the python-app GitHub repository"
  type        = string
}

variable "runner_image" {
  description = "Image name and tag for ARC scale set runners, without the Docker Hub user (set from ACTIONS_RUNNER_IMAGE in config.sh)"
  type        = string
}

variable "legacy_runner_image" {
  description = "Image name and tag for the legacy runner kept during migration"
  type        = string
}

variable "docker_user" {
  description = "Docker Hub user or namespace that owns the runner image (DOCKER_USER in config.sh)"
  type        = string
}
