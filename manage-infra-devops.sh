#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.sh"
source "${SCRIPT_DIR}/secrets.sh"
source "${SCRIPT_DIR}/shared.sh"

ACTION="${1:-deploy}"
case "${ACTION}" in
  deploy|plan|stop|undeploy) ;;
  *) SetError "Usage: $0 [deploy|plan|stop|undeploy]"; exit 1 ;;
esac

if ! docker info >/dev/null 2>&1; then
  SetError "Docker is not running."
  exit 1
fi

if [[ -t 1 && -n "${TERM:-}" ]]; then
  clear
fi

if [[ "${ACTION}" == "stop" ]]; then
  SetTopHeading "Stop kind cluster '${CLUSTER_NAME}'"
  if ! nodes=$(docker ps -q --filter "label=io.x-k8s.kind.cluster=${CLUSTER_NAME}"); then
    SetError "Could not list nodes for kind cluster '${CLUSTER_NAME}'."
    exit 1
  fi

  if [[ -z "${nodes}" ]]; then
    SetInfo "Cluster '${CLUSTER_NAME}' has no running nodes."
    exit 0
  fi

  while IFS= read -r node; do
    [[ -n "${node}" ]] || continue
    SetComment "Stopping node '${node}'."
    if ! docker stop "${node}" >/dev/null; then
      SetError "Could not stop node '${node}' in kind cluster '${CLUSTER_NAME}'."
      exit 1
    fi
  done <<< "${nodes}"
  SetInfo "Cluster '${CLUSTER_NAME}' is stopped."
  exit 0
fi

for tool in kind kubectl; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    SetError "'${tool}' is not installed."
    exit 1
  fi
done

if ! command -v tofu >/dev/null 2>&1 && ! command -v terraform >/dev/null 2>&1; then
  SetError "Neither OpenTofu (tofu) nor Terraform is installed."
  exit 1
fi

if [[ "${ACTION}" == "undeploy" ]]; then
  SetTopHeading "Undeploy kind cluster '${CLUSTER_NAME}'"
  if ! contexts=$(kubectl config get-contexts -o name); then
    SetError "Could not list kube contexts."
    exit 1
  fi
  if grep -Fxq -- "${CONTEXT}" <<< "${contexts}"; then
    SetHeading "Phase 1/3: destroy ArgoCD apps (terraform)"
    "${SCRIPT_DIR}/02.argocd-terraform/terraform-kind.sh" destroy

    SetHeading "Phase 2/3: destroy infra (terraform)"
    "${SCRIPT_DIR}/01.terraform-infra/terraform-kind.sh" destroy
  else
    SetInfo "Context '${CONTEXT}' not found, skipping terraform destroy."
  fi

  SetHeading "Phase 3/3: delete kind cluster '${CLUSTER_NAME}'"
  if ! clusters=$(kind get clusters); then
    SetError "Could not list kind clusters."
    exit 1
  fi
  if grep -Fxq -- "${CLUSTER_NAME}" <<< "${clusters}"; then
    kind delete cluster --name "${CLUSTER_NAME}"
  else
    SetInfo "Cluster '${CLUSTER_NAME}' does not exist, nothing to delete."
  fi

  SetInfo "Done. Cluster '${CLUSTER_NAME}' is removed."
  exit 0
fi

TF_ACTION="apply"
if [[ "${ACTION}" == "plan" ]]; then
  SetTopHeading "Plan kind cluster '${CLUSTER_NAME}'"
  TF_ACTION="plan"
else
  SetTopHeading "Deploy kind cluster '${CLUSTER_NAME}'"
fi

SetHeading "Phase 1/3: create/start kind cluster '${CLUSTER_NAME}'"
"${SCRIPT_DIR}/00.kind/create-cluster.sh"

SetHeading "Phase 2/3: terraform infra (${TF_ACTION})"
"${SCRIPT_DIR}/01.terraform-infra/terraform-kind.sh" "${TF_ACTION}"

SetHeading "Phase 3/3: terraform ArgoCD and apps (${TF_ACTION})"
"${SCRIPT_DIR}/02.argocd-terraform/terraform-kind.sh" "${TF_ACTION}"

store_argocd_password() {
  local password=""
  password=$(kubectl --context "${CONTEXT}" -n "${NS_ARGOCD}" get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' 2>/dev/null | base64 -d 2>/dev/null || true)
  if [[ -z "${password}" ]]; then
    SetWarning "ArgoCD initial admin secret not found, secrets.sh unchanged."
    return 0
  fi

  local secrets="${SCRIPT_DIR}/secrets.sh"
  local tmp
  tmp=$(mktemp)
  grep -v '^ARGOCD_PASSWORD=' "${secrets}" > "${tmp}" || true
  printf 'ARGOCD_PASSWORD="%s"\n' "${password}" >> "${tmp}"
  mv "${tmp}" "${secrets}"
  SetInfo "ARGOCD_PASSWORD written to secrets.sh"
}

if [[ "${ACTION}" == "deploy" ]]; then
  store_argocd_password
fi

SetInfo "Done. Open ArgoCD: kubectl -n ${NS_ARGOCD} port-forward svc/argocd-server 8080:443, then https://localhost:8080 (user 'admin')"
SetInfo "Admin password: kubectl -n ${NS_ARGOCD} get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
