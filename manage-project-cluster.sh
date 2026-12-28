#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLATFORM_ROOT="${PLATFORM_DIR:-${SCRIPT_DIR}/../local-k8s-platform}"
if [[ ! -f "${PLATFORM_ROOT}/config.sh" || ! -f "${PLATFORM_ROOT}/shared.sh" ]]; then
  printf 'ERROR: Platform configuration not found at %s.\n' "${PLATFORM_ROOT}" >&2
  exit 1
fi
PLATFORM_ROOT="$(cd -- "${PLATFORM_ROOT}" && pwd -P)"
source "${PLATFORM_ROOT}/config.sh"
if [[ -f "${PLATFORM_ROOT}/secrets.sh" ]]; then
  source "${PLATFORM_ROOT}/secrets.sh"
fi
source "${PLATFORM_ROOT}/shared.sh"
CaptureSharedAccounts
readonly PLATFORM_CLUSTER_NAME="${CLUSTER_NAME}"
readonly PLATFORM_CONTEXT="${CONTEXT}"

export SHARED_PLATFORM_CONTEXT=1
source "${SCRIPT_DIR}/config.sh"
if [[ -f "${SCRIPT_DIR}/secrets.sh" ]]; then
  source "${SCRIPT_DIR}/secrets.sh"
fi
source "${SCRIPT_DIR}/shared.sh"
RestoreSharedAccounts

if [[ "${CLUSTER_NAME}" != "${PLATFORM_CLUSTER_NAME}" || "${CONTEXT}" != "${PLATFORM_CONTEXT}" || "${PLATFORM_DIR}" != "${PLATFORM_ROOT}" ]]; then
  SetError "Project configuration must not change the shared platform cluster or platform directory."
  exit 1
fi

ACTION="${1:-deploy}"
case "${ACTION}" in
  deploy|plan|undeploy) ;;
  stop) SetError "Only the platform manager can stop the shared cluster."; exit 1 ;;
  *) SetError "Usage: $0 [deploy|plan|undeploy]"; exit 1 ;;
esac

if ! command -v kubectl >/dev/null 2>&1; then
  SetError "'kubectl' is not installed."
  exit 1
fi
if ! kubectl --context "${PLATFORM_CONTEXT}" --request-timeout=5s get --raw=/readyz >/dev/null 2>&1; then
  SetError "The shared platform context '${PLATFORM_CONTEXT}' is not ready. Deploy the base platform first."
  exit 1
fi
if [[ ! -x "${SCRIPT_DIR}/cluster-config/manage-project.sh" ]]; then
  SetError "The project integration is not installed yet."
  exit 1
fi

export PLATFORM_DIR="${PLATFORM_ROOT}"
"${SCRIPT_DIR}/cluster-config/manage-project.sh" "${ACTION}"
