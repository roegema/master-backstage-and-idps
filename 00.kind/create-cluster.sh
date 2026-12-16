#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../config.sh"
source "${SCRIPT_DIR}/../shared.sh"

if ! docker info >/dev/null 2>&1; then
  SetError "Docker is not running."
  exit 1
fi

for tool in kind kubectl; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    SetError "'${tool}' is not installed."
    exit 1
  fi
done

if ! clusters=$(kind get clusters); then
  SetError "Could not list kind clusters."
  exit 1
fi

SetHeading "Stop other kind clusters"
while IFS= read -r cluster; do
  [[ -n "${cluster}" && "${cluster}" != "${CLUSTER_NAME}" ]] || continue
  if ! nodes=$(kind get nodes --name "${cluster}"); then
    SetError "Could not list nodes for kind cluster '${cluster}'."
    exit 1
  fi
  SetInfo "Stopping kind cluster '${cluster}'."
  while IFS= read -r node; do
    [[ -n "${node}" ]] || continue
    SetComment "Stopping node '${node}'."
    if ! docker stop "${node}" >/dev/null; then
      SetError "Could not stop node '${node}' in kind cluster '${cluster}'."
      exit 1
    fi
  done <<< "${nodes}"
done <<< "${clusters}"

SetHeading "Create or start kind cluster '${CLUSTER_NAME}'"
if grep -Fxq -- "${CLUSTER_NAME}" <<< "${clusters}"; then
  SetInfo "Cluster '${CLUSTER_NAME}' already exists, starting its nodes."
  if ! ids=$(docker ps -aq --filter "label=io.x-k8s.kind.cluster=${CLUSTER_NAME}"); then
    SetError "Could not list nodes for kind cluster '${CLUSTER_NAME}'."
    exit 1
  fi
  while IFS= read -r id; do
    [[ -n "${id}" ]] || continue
    docker start "${id}" >/dev/null
  done <<< "${ids}"
else
  SetInfo "Cluster '${CLUSTER_NAME}' does not exist, creating it."
  kind create cluster --name "${CLUSTER_NAME}" --config "${SCRIPT_DIR}/kind.yaml"
fi

kubectl config use-context "${CONTEXT}" >/dev/null

SetInfo "Waiting for the Kubernetes API to become ready."
ready="false"
for _ in $(seq 1 36); do
  if kubectl --context "${CONTEXT}" --request-timeout=5s get --raw=/readyz >/dev/null 2>&1; then
    ready="true"
    break
  fi
  sleep 5
done
if [[ "${ready}" != "true" ]]; then
  SetError "Kubernetes API for '${CONTEXT}' did not become ready."
  exit 1
fi
SetComment "Kubernetes API is ready."
