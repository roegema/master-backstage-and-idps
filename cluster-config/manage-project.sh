#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd -P)"
PLATFORM_ROOT="${PLATFORM_DIR:-${PROJECT_ROOT}/../local-k8s-platform}"
if [[ ! -f "${PLATFORM_ROOT}/config.sh" || ! -f "${PLATFORM_ROOT}/shared.sh" ]]; then
  printf 'ERROR: Platform configuration is unavailable.\n' >&2
  exit 1
fi
PLATFORM_ROOT="$(cd -- "${PLATFORM_ROOT}" && pwd -P)"
source "${PLATFORM_ROOT}/config.sh"
if [[ -f "${PLATFORM_ROOT}/secrets.sh" ]]; then source "${PLATFORM_ROOT}/secrets.sh"; fi
source "${PLATFORM_ROOT}/shared.sh"
CaptureSharedAccounts
readonly EXPECTED_CLUSTER="${CLUSTER_NAME}"
readonly EXPECTED_CONTEXT="${CONTEXT}"
export SHARED_PLATFORM_CONTEXT=1
source "${PROJECT_ROOT}/config.sh"
unset PYAPP_GITHUB_TOKEN_RUNNER GITHUB_TOKEN_RUNNERS
if [[ -f "${PROJECT_ROOT}/secrets.sh" ]]; then source "${PROJECT_ROOT}/secrets.sh"; fi
source "${PROJECT_ROOT}/shared.sh"
RestoreSharedAccounts

if [[ "${CLUSTER_NAME}" != "${EXPECTED_CLUSTER}" || "${CONTEXT}" != "${EXPECTED_CONTEXT}" || "${PLATFORM_DIR}" != "${PLATFORM_ROOT}" ]]; then
  SetError "Project configuration must not change the shared platform identity."
  exit 1
fi
ACTION="${1:-deploy}"
case "${ACTION}" in deploy|plan|undeploy) ;; *) SetError "Usage: $0 [deploy|plan|undeploy]"; exit 1 ;; esac
for tool in kubectl jq; do
  if ! command -v "${tool}" >/dev/null 2>&1; then SetError "'${tool}' is not installed."; exit 1; fi
done
if ! kubectl --context "${CONTEXT}" --request-timeout=5s get --raw=/readyz >/dev/null 2>&1; then
  SetError "The shared platform context '${CONTEXT}' is not ready."
  exit 1
fi

PYAPP_RUNNER_IMAGE_FULL="${DOCKER_USER}/${PYAPP_RUNNER_IMAGE}"
PROJECT_SETTINGS="GITHUB_USER DOCKER_USER BACKSTAGE_PROJECT_OWNER PYAPP_REPO_NAME PYAPP_HOST PYAPP_TLS_SECRET PYAPP_NAMESPACE NS_ARGOCD PYAPP_RUNNER_NAMESPACE PYAPP_RUNNER_SECRET PYAPP_RUNNER_NAME PYAPP_RUNNER_CHART_VERSION PYAPP_RUNNER_DIND_IMAGE PYAPP_RUNNER_IMAGE_FULL BSAPP_NAMESPACE BSAPP_HOST BSAPP_CHART_VERSION BSAPP_IMAGE_VERSION BSAPP_POSTGRESQL_CHART_VERSION BSAPP_POSTGRES_IMAGE_DIGEST BSAPP_STORAGE_CLASS BSAPP_DATABASE_USER BSAPP_DATABASE_NAME BSAPP_RELEASE BSAPP_POSTGRES_RELEASE BSAPP_DB_SECRET BSAPP_GITHUB_SECRET BSAPP_GITHUB_AUTH_SECRET BSAPP_TLS_SECRET"
for setting in ${PROJECT_SETTINGS}; do
  if [[ ! "${!setting:-}" =~ ^[A-Za-z0-9._:/+-]+$ ]]; then
    SetError "Missing or invalid project setting '${setting}'."
    exit 1
  fi
done

render_application() {
  local manifest setting token
  manifest=$(<"${SCRIPT_DIR}/$1.yaml")
  for setting in ${PROJECT_SETTINGS}; do
    token="@@${setting}@@"
    manifest="${manifest//${token}/${!setting}}"
  done
  if [[ "${manifest}" == *@@*@@* ]]; then SetError "Unresolved Application template placeholder."; return 1; fi
  printf '%s\n' "${manifest}"
}

check_application_ownership() {
  local application="$1" existing owner
  existing=$(kubectl --context "${CONTEXT}" -n "${NS_ARGOCD}" get application "${application}" --ignore-not-found -o json) || return 1
  if [[ -n "${existing}" ]]; then
    owner=$(printf '%s' "${existing}" | jq -r '.metadata.labels["app.kubernetes.io/managed-by"] // ""')
    if [[ "${owner}" != "${BACKSTAGE_PROJECT_OWNER}" ]]; then
      SetError "Application '${application}' already exists and is not owned by this project."
      return 1
    fi
  fi
}

check_secret_ownership() {
  local namespace="$1" secret="$2" existing owner
  existing=$(kubectl --context "${CONTEXT}" -n "${namespace}" get secret "${secret}" --ignore-not-found -o name) || return 1
  if [[ -n "${existing}" ]]; then
    owner=$(kubectl --context "${CONTEXT}" -n "${namespace}" get secret "${secret}" -o 'jsonpath={.metadata.labels.app\.kubernetes\.io/managed-by}') || return 1
    if [[ "${owner}" != "${BACKSTAGE_PROJECT_OWNER}" ]]; then
      SetError "Secret '${secret}' in namespace '${namespace}' is not owned by this project."
      return 1
    fi
  fi
}

wait_for_application() {
  local application="$1" state attempt elapsed=0
  SetInfo "Waiting for Argo CD application '${application}' to become Synced and Healthy."
  for ((attempt = 1; attempt <= 120; attempt++)); do
    state=$(kubectl --context "${CONTEXT}" -n "${NS_ARGOCD}" get application "${application}" -o jsonpath='{.status.sync.status}{" "}{.status.health.status}' 2>/dev/null || true)
    if [[ "${state}" == "Synced Healthy" ]]; then SetInfo "Application '${application}' is Synced and Healthy."; return 0; fi
    if (( attempt > 1 && (attempt - 1) % 6 == 0 )); then
      SetInfo "Still waiting for application '${application}' (current state: ${state:-unknown}; elapsed: about ${elapsed}s)."
    fi
    sleep 5
    elapsed=$((elapsed + 5))
  done
  SetError "Application '${application}' did not become Synced and Healthy (last state: ${state:-unknown})."
  return 1
}

for application in python-app backstage-python-runner backstage-postgresql backstage-app; do
  check_application_ownership "${application}"
done

case "${ACTION}" in
  plan)
    for template in python-app python-runner postgresql backstage-app; do
      result=0
      render_application "${template}" | kubectl --context "${CONTEXT}" diff -f - >/dev/null || result=$?
      if [[ ${result} -gt 1 ]]; then exit "${result}"; fi
      if [[ ${result} == 1 ]]; then
        SetInfo "Application '${template}' has changes."
      else
        SetInfo "Application '${template}' is unchanged."
      fi
    done
    SetInfo "Plan does not create namespaces, credentials, or certificates."
    ;;
  deploy)
    BSAPP_GITHUB_TOKEN="${BSAPP_GITHUB_TOKEN:-${GITHUB_TOKEN:-}}"
    for credential in PYAPP_GITHUB_TOKEN_RUNNER BSAPP_POSTGRES_PASSWORD BSAPP_AUTH_GITHUB_CLIENT_ID BSAPP_AUTH_GITHUB_CLIENT_SECRET BSAPP_GITHUB_TOKEN; do
      if [[ -z "${!credential:-}" ]]; then SetError "${credential} is required; see the project secrets.sh.example."; exit 1; fi
    done
    if ! command -v mkcert >/dev/null 2>&1; then SetError "'mkcert' is not installed."; exit 1; fi
    if ! command -v openssl >/dev/null 2>&1; then SetError "'openssl' is not installed."; exit 1; fi
    kubectl --context "${CONTEXT}" -n arc-systems get serviceaccount arc-controller-gha-rs-controller >/dev/null
    kubectl --context "${CONTEXT}" -n argocd get application arc-controller >/dev/null
    for namespace in "${PYAPP_NAMESPACE}" "${PYAPP_RUNNER_NAMESPACE}" "${BSAPP_NAMESPACE}"; do
      existing_namespace=$(kubectl --context "${CONTEXT}" get namespace "${namespace}" --ignore-not-found -o name)
      if [[ -z "${existing_namespace}" ]]; then
        kubectl --context "${CONTEXT}" create namespace "${namespace}" >/dev/null
      fi
    done
    check_secret_ownership "${PYAPP_NAMESPACE}" "${PYAPP_TLS_SECRET}"
    check_secret_ownership "${PYAPP_RUNNER_NAMESPACE}" "${PYAPP_RUNNER_SECRET}"
    check_secret_ownership "${BSAPP_NAMESPACE}" "${BSAPP_TLS_SECRET}"
    check_secret_ownership "${BSAPP_NAMESPACE}" "${BSAPP_DB_SECRET}"
    check_secret_ownership "${BSAPP_NAMESPACE}" "${BSAPP_GITHUB_SECRET}"
    check_secret_ownership "${BSAPP_NAMESPACE}" "${BSAPP_GITHUB_AUTH_SECRET}"
    existing_db_secret=$(kubectl --context "${CONTEXT}" -n "${BSAPP_NAMESPACE}" get secret "${BSAPP_DB_SECRET}" --ignore-not-found -o name)
    existing_db_pvc=$(kubectl --context "${CONTEXT}" -n "${BSAPP_NAMESPACE}" get pvc "data-${BSAPP_POSTGRES_RELEASE}-0" --ignore-not-found -o name)
    if [[ -n "${existing_db_pvc}" && -z "${existing_db_secret}" ]]; then
      SetError "The PostgreSQL PVC exists but its database Secret is missing; restore the original credential before deploying."
      exit 1
    fi
    if [[ -n "${existing_db_secret}" ]]; then
      existing_db_password=$(kubectl --context "${CONTEXT}" -n "${BSAPP_NAMESPACE}" get secret "${BSAPP_DB_SECRET}" -o 'jsonpath={.data.password}')
      desired_db_password=$(printf '%s' "${BSAPP_POSTGRES_PASSWORD}" | base64 | tr -d '\n')
      if [[ -z "${existing_db_password}" || "${existing_db_password}" != "${desired_db_password}" ]]; then
        SetError "The existing PostgreSQL credential differs from BSAPP_POSTGRES_PASSWORD; rotate it explicitly before deploying."
        exit 1
      fi
    fi
    umask 077
    temp_dir=$(mktemp -d)
    trap 'rm -rf "${temp_dir}"' EXIT
    TRUST_STORES=system mkcert -install
    if kubectl --context "${CONTEXT}" -n "${PYAPP_NAMESPACE}" get secret "${PYAPP_TLS_SECRET}" -o json 2>/dev/null |
      jq -er '.data["tls.crt"] | @base64d' > "${temp_dir}/existing.crt" &&
      openssl x509 -in "${temp_dir}/existing.crt" -checkend 2592000 -noout >/dev/null 2>&1 &&
      openssl verify -CAfile "$(mkcert -CAROOT)/rootCA.pem" -verify_hostname "${PYAPP_HOST}" "${temp_dir}/existing.crt" >/dev/null 2>&1; then
      SetInfo "Existing Python TLS certificate is valid."
    else
      TRUST_STORES=system mkcert -cert-file "${temp_dir}/tls.crt" -key-file "${temp_dir}/tls.key" "${PYAPP_HOST}"
      kubectl --context "${CONTEXT}" -n "${PYAPP_NAMESPACE}" create secret tls "${PYAPP_TLS_SECRET}" \
        --cert "${temp_dir}/tls.crt" --key "${temp_dir}/tls.key" --dry-run=client -o json |
        jq --arg owner "${BACKSTAGE_PROJECT_OWNER}" '.metadata.labels["app.kubernetes.io/managed-by"] = $owner' |
        kubectl --context "${CONTEXT}" apply -f - >/dev/null
    fi
    printf '%s' "${PYAPP_GITHUB_TOKEN_RUNNER}" |
      kubectl --context "${CONTEXT}" -n "${PYAPP_RUNNER_NAMESPACE}" create secret generic "${PYAPP_RUNNER_SECRET}" \
        --from-file=github_token=/dev/stdin --dry-run=client -o json |
      jq --arg owner "${BACKSTAGE_PROJECT_OWNER}" '.metadata.labels["app.kubernetes.io/managed-by"] = $owner' |
      kubectl --context "${CONTEXT}" apply -f - >/dev/null
    if kubectl --context "${CONTEXT}" -n "${BSAPP_NAMESPACE}" get secret "${BSAPP_TLS_SECRET}" -o json 2>/dev/null |
      jq -er '.data["tls.crt"] | @base64d' > "${temp_dir}/bsapp-existing.crt" &&
      openssl x509 -in "${temp_dir}/bsapp-existing.crt" -checkend 2592000 -noout >/dev/null 2>&1 &&
      openssl verify -CAfile "$(mkcert -CAROOT)/rootCA.pem" -verify_hostname "${BSAPP_HOST}" "${temp_dir}/bsapp-existing.crt" >/dev/null 2>&1; then
      SetInfo "Existing Backstage TLS certificate is valid."
    else
      TRUST_STORES=system mkcert -cert-file "${temp_dir}/bsapp.crt" -key-file "${temp_dir}/bsapp.key" "${BSAPP_HOST}"
      kubectl --context "${CONTEXT}" -n "${BSAPP_NAMESPACE}" create secret tls "${BSAPP_TLS_SECRET}" \
        --cert "${temp_dir}/bsapp.crt" --key "${temp_dir}/bsapp.key" --dry-run=client -o json |
        jq --arg owner "${BACKSTAGE_PROJECT_OWNER}" '.metadata.labels["app.kubernetes.io/managed-by"] = $owner' |
        kubectl --context "${CONTEXT}" apply -f - >/dev/null
    fi
    printf '%s' "${BSAPP_POSTGRES_PASSWORD}" > "${temp_dir}/db-password"
    printf '%s' "${BSAPP_GITHUB_TOKEN}" > "${temp_dir}/github-token"
    printf '%s' "${BSAPP_AUTH_GITHUB_CLIENT_ID}" > "${temp_dir}/github-client-id"
    printf '%s' "${BSAPP_AUTH_GITHUB_CLIENT_SECRET}" > "${temp_dir}/github-client-secret"
    kubectl --context "${CONTEXT}" -n "${BSAPP_NAMESPACE}" create secret generic "${BSAPP_DB_SECRET}" \
      --from-file=password="${temp_dir}/db-password" --dry-run=client -o json |
      jq --arg owner "${BACKSTAGE_PROJECT_OWNER}" --arg host "${BSAPP_POSTGRES_RELEASE}" --arg user "${BSAPP_DATABASE_USER}" --arg database "${BSAPP_DATABASE_NAME}" \
        '.metadata.labels["app.kubernetes.io/managed-by"] = $owner | .data.host = ($host | @base64) | .data.user = ($user | @base64) | .data.database = ($database | @base64)' |
      kubectl --context "${CONTEXT}" apply -f - >/dev/null
    kubectl --context "${CONTEXT}" -n "${BSAPP_NAMESPACE}" create secret generic "${BSAPP_GITHUB_SECRET}" \
      --from-file=token="${temp_dir}/github-token" --dry-run=client -o json |
      jq --arg owner "${BACKSTAGE_PROJECT_OWNER}" '.metadata.labels["app.kubernetes.io/managed-by"] = $owner' |
      kubectl --context "${CONTEXT}" apply -f - >/dev/null
    kubectl --context "${CONTEXT}" -n "${BSAPP_NAMESPACE}" create secret generic "${BSAPP_GITHUB_AUTH_SECRET}" \
      --from-file=client-id="${temp_dir}/github-client-id" --from-file=client-secret="${temp_dir}/github-client-secret" --dry-run=client -o json |
      jq --arg owner "${BACKSTAGE_PROJECT_OWNER}" '.metadata.labels["app.kubernetes.io/managed-by"] = $owner' |
      kubectl --context "${CONTEXT}" apply -f - >/dev/null
    for template in python-app python-runner postgresql; do
      render_application "${template}" | kubectl --context "${CONTEXT}" apply -f -
    done
    wait_for_application python-app
    wait_for_application backstage-python-runner
    wait_for_application backstage-postgresql
    printf '%s\n' "${BSAPP_DATABASE_USER}" |
      kubectl --context "${CONTEXT}" -n "${BSAPP_NAMESPACE}" exec -i "${BSAPP_POSTGRES_RELEASE}-0" -- sh -eu -c '
        IFS= read -r database_user
        password_file="${POSTGRES_POSTGRES_PASSWORD_FILE:-${POSTGRES_PASSWORD_FILE:-}}"
        test -n "${password_file}" && test -r "${password_file}"
        export PGPASSWORD="$(cat "${password_file}")"
        psql -X -q -v ON_ERROR_STOP=1 -h 127.0.0.1 -U postgres -d postgres -c "ALTER ROLE \"${database_user}\" CREATEDB"
      '
    render_application backstage-app | kubectl --context "${CONTEXT}" apply -f -
    wait_for_application backstage-app
    ;;
  undeploy)
    for application in backstage-app backstage-postgresql python-app backstage-python-runner; do
      kubectl --context "${CONTEXT}" -n "${NS_ARGOCD}" delete application "${application}" --ignore-not-found --wait=true --timeout=300s
    done
    for entry in "${PYAPP_NAMESPACE}:${PYAPP_TLS_SECRET}" "${PYAPP_RUNNER_NAMESPACE}:${PYAPP_RUNNER_SECRET}" "${BSAPP_NAMESPACE}:${BSAPP_TLS_SECRET}" "${BSAPP_NAMESPACE}:${BSAPP_GITHUB_SECRET}" "${BSAPP_NAMESPACE}:${BSAPP_GITHUB_AUTH_SECRET}"; do
      namespace="${entry%%:*}"
      secret="${entry#*:}"
      kubectl --context "${CONTEXT}" -n "${namespace}" delete secret --field-selector="metadata.name=${secret}" -l "app.kubernetes.io/managed-by=${BACKSTAGE_PROJECT_OWNER}" --ignore-not-found
    done
    SetInfo "Project Applications and application secrets removed; PostgreSQL credentials, PVCs, namespaces, and shared services remain."
    ;;
esac
