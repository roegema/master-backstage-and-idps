#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../config.sh"
source "${SCRIPT_DIR}/../secrets.sh"
source "${SCRIPT_DIR}/../shared.sh"

ACTION="${1:-apply}"
case "${ACTION}" in
  plan|apply|destroy) ;;
  *) SetError "Usage: $0 [plan|apply|destroy]"; exit 1 ;;
esac

if command -v tofu >/dev/null 2>&1; then
  TF="tofu"
elif command -v terraform >/dev/null 2>&1; then
  TF="terraform"
else
  SetError "Neither OpenTofu (tofu) nor Terraform is installed."
  exit 1
fi

if [[ -z "${GITHUB_USER:-}" || -z "${GITHUB_TOKEN:-}" ]]; then
  SetError "GITHUB_USER and GITHUB_TOKEN must be set in secrets.sh."
  exit 1
fi

if ! contexts=$(kubectl config get-contexts -o name); then
  SetError "Could not list kube contexts."
  exit 1
fi
if ! grep -Fxq -- "${CONTEXT}" <<< "${contexts}"; then
  SetError "Kube context '${CONTEXT}' not found, run 00.kind/create-cluster.sh first."
  exit 1
fi

export TF_VAR_kube_context="${CONTEXT}"
export TF_VAR_github_user="${GITHUB_USER}"
export TF_VAR_github_token="${GITHUB_TOKEN}"
export TF_VAR_ns_nginx="${NS_NGINX}"
export TF_VAR_ns_cert_manager="${NS_CM}"
export TF_VAR_ns_ars="${NS_ARS}"
export TF_VAR_ns_arc_runners="${NS_ARC_RUNNERS}"
export TF_VAR_cert_manager_version="${CERT_MANAGER_VERSION}"
export TF_VAR_arc_version="${ARC_VERSION}"
export TF_VAR_keep_legacy_runner="${KEEP_LEGACY_RUNNER}"
export TF_VAR_app_repo_name="${APP_REPO_NAME}"
export TF_VAR_docker_user="${DOCKER_USER}"
export TF_VAR_runner_image="${ACTIONS_RUNNER_IMAGE}"
export TF_VAR_legacy_runner_image="${LEGACY_ACTIONS_RUNNER_IMAGE}"

cd "${SCRIPT_DIR}"
"${TF}" init -input=false
if [[ "${ACTION}" == "plan" ]]; then
  "${TF}" plan
else
  "${TF}" "${ACTION}" -auto-approve
fi
