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

if [[ -z "${GITHUB_USER:-}" ]]; then
  SetError "GITHUB_USER must be set in secrets.sh."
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
export TF_VAR_app_repo_name="${APP_REPO_NAME}"
export TF_VAR_ns_argocd="${NS_ARGOCD}"
export TF_VAR_ns_python="${NS_PYTHON}"
export TF_VAR_argocd_host="${ARGOCD_HOST}"

cd "${SCRIPT_DIR}"
"${TF}" init -input=false
if [[ "${ACTION}" == "plan" ]]; then
  "${TF}" plan
else
  "${TF}" "${ACTION}" -auto-approve
fi
