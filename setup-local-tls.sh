#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.sh"

TLS_SECRET_NAME="local-dev-tls"
HOSTS=("${PYTHON_APP_HOST}" "${ARGOCD_HOST}" "${BACKSTAGE_HOST}")
NAMESPACES=("${NS_ARGOCD}" "${NS_PYTHON}" "${NS_BACKSTAGE}")

for command_name in mkcert kubectl; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    printf 'Required command not found: %s\n' "${command_name}" >&2
    exit 1
  fi
done

if ! kubectl config get-contexts -o name | grep -Fxq -- "${CONTEXT}"; then
  printf 'Kubernetes context not found: %s\n' "${CONTEXT}" >&2
  exit 1
fi

TRUST_STORES=system mkcert -install

umask 077
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TEMP_DIR}"' EXIT

TRUST_STORES=system mkcert \
  -cert-file "${TEMP_DIR}/tls.crt" \
  -key-file "${TEMP_DIR}/tls.key" \
  "${HOSTS[@]}"

for namespace in "${NAMESPACES[@]}"; do
  if ! kubectl --context "${CONTEXT}" get namespace "${namespace}" >/dev/null 2>&1; then
    printf 'Namespace not found: %s. Deploy all applications first.\n' "${namespace}" >&2
    exit 1
  fi

  kubectl --context "${CONTEXT}" create secret tls "${TLS_SECRET_NAME}" \
    --namespace "${namespace}" \
    --cert "${TEMP_DIR}/tls.crt" \
    --key "${TEMP_DIR}/tls.key" \
    --dry-run=client \
    -o yaml \
    | kubectl --context "${CONTEXT}" apply -f -
done

printf 'Local HTTPS certificate installed in namespaces: %s\n' "${NAMESPACES[*]}"
