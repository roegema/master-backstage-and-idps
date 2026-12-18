#!/usr/bin/env bash
# Usage: manage-infra-backstage.sh [deploy|verify|stop|undeploy|local]
# Requires the kind cluster from manage-infra-devops.sh to exist for deploy/verify/undeploy.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.sh"
source "${SCRIPT_DIR}/shared.sh"

BACKSTAGE_DIR="${SCRIPT_DIR}/backstage-app"

ACTION="${1:-deploy}"
case "${ACTION}" in
  deploy|verify|stop|undeploy|local) ;;
  *) SetError "Usage: $0 [deploy|verify|stop|undeploy|local]"; exit 1 ;;
esac

require_docker() {
  if ! docker info >/dev/null 2>&1; then
    SetError "Docker is not running."
    exit 1
  fi
}

has_context() {
  kubectl config get-contexts -o name | grep -Fxq -- "${CONTEXT}"
}

require_context() {
  if ! command -v kubectl >/dev/null 2>&1; then
    SetError "'kubectl' is not installed."
    exit 1
  fi
  if ! has_context; then
    SetError "Context '${CONTEXT}' not found. Run ./manage-infra-devops.sh deploy first."
    exit 1
  fi
  kubectl config use-context "${CONTEXT}" >/dev/null
}

deploy() {
  SetTopHeading "Deploy Backstage on kind cluster '${CLUSTER_NAME}'"
  require_context

  SetHeading "Phase 1/3: Kubernetes secrets"
  "${BACKSTAGE_DIR}/setup-secrets.sh"

  SetHeading "Phase 2/3: PostgreSQL"
  "${BACKSTAGE_DIR}/setup-postgresql.sh"

  SetHeading "Phase 3/3: Backstage"
  "${BACKSTAGE_DIR}/setup-backstage.sh"

  SetInfo "Done. Verify with: ./manage-infra-backstage.sh verify"
}

verify() {
  SetTopHeading "Verify Backstage on kind cluster '${CLUSTER_NAME}'"
  require_context
  "${BACKSTAGE_DIR}/verify-platform.sh"
}

stop() {
  SetTopHeading "Stop kind cluster '${CLUSTER_NAME}'"
  require_docker

  if ! nodes=$(docker ps -q --filter "label=io.x-k8s.kind.cluster=${CLUSTER_NAME}"); then
    SetError "Could not list nodes for kind cluster '${CLUSTER_NAME}'."
    exit 1
  fi

  if [[ -z "${nodes}" ]]; then
    SetInfo "Cluster '${CLUSTER_NAME}' has no running nodes."
    return 0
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
}

undeploy() {
  SetTopHeading "Undeploy Backstage from kind cluster '${CLUSTER_NAME}'"

  if ! command -v kubectl >/dev/null 2>&1 || ! has_context; then
    SetInfo "Context '${CONTEXT}' not found, nothing to undeploy."
    return 0
  fi
  kubectl config use-context "${CONTEXT}" >/dev/null

  SetHeading "Phase 1/2: uninstall Helm releases"
  for release in "${BACKSTAGE_RELEASE}" "${POSTGRES_RELEASE}"; do
    if helm status "${release}" -n "${NS_BACKSTAGE}" >/dev/null 2>&1; then
      helm uninstall "${release}" -n "${NS_BACKSTAGE}" --wait
      SetComment "Release '${release}' uninstalled."
    else
      SetInfo "Release '${release}' not found."
    fi
  done

  SetHeading "Phase 2/2: delete namespace '${NS_BACKSTAGE}'"
  if kubectl get namespace "${NS_BACKSTAGE}" >/dev/null 2>&1; then
    SetWarning "Deletes all secrets, the ingress and the PostgreSQL volume (catalog data)."
    kubectl delete namespace "${NS_BACKSTAGE}" --wait
    SetComment "Namespace '${NS_BACKSTAGE}' deleted."
  else
    SetInfo "Namespace '${NS_BACKSTAGE}' does not exist."
  fi

  SetInfo "Done. Backstage is removed from '${CLUSTER_NAME}'."
}

local_start() {
  SetTopHeading "Start local Backstage (Docker Compose)"
  require_docker
  "${BACKSTAGE_DIR}/start-local-backstage.sh"
}

case "${ACTION}" in
  deploy) deploy ;;
  verify) verify ;;
  stop) stop ;;
  undeploy) undeploy ;;
  local) local_start ;;
esac
