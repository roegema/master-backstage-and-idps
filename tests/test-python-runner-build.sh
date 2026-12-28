#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
PLATFORM_ROOT="${PLATFORM_DIR:-${PROJECT_ROOT}/../local-k8s-platform}"
source "${PLATFORM_ROOT}/config.sh"
source "${PROJECT_ROOT}/config.sh"
expected_repository="${DOCKER_USER}/${PYAPP_RUNNER_IMAGE%:*}"
temp_dir=$(mktemp -d)
trap 'rm -rf "${temp_dir}"' EXIT

cat > "${temp_dir}/docker" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${MOCK_DOCKER_LOG}"
EOF
cat > "${temp_dir}/python3" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' '20990101.02'
EOF
cat > "${temp_dir}/date" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' '20990101'
EOF
chmod +x "${temp_dir}/docker" "${temp_dir}/python3" "${temp_dir}/date"
export PATH="${temp_dir}:${PATH}"
export MOCK_DOCKER_LOG="${temp_dir}/docker.log"
unset IMAGE PLATFORM

push_output=$("${PROJECT_ROOT}/cluster-config/images/python-runner/build-and-push.sh" --push)
[[ "${push_output}" == *"Done: ${expected_repository}:20990101.02 (linux/amd64,linux/arm64, push)"* ]]
[[ "${push_output}" == *"Also pushed: ${expected_repository}:latest"* ]]
grep -Fq -- "--tag ${expected_repository}:latest --tag ${expected_repository}:20990101.02 --push" "${MOCK_DOCKER_LOG}"
if [[ "${expected_repository}:${PYAPP_RUNNER_IMAGE##*:}" != "${expected_repository}:20990101.02" ]] &&
  grep -Fq -- "--tag ${expected_repository}:${PYAPP_RUNNER_IMAGE##*:}" "${MOCK_DOCKER_LOG}"; then
  printf 'The configured deployment tag was pushed unexpectedly.\n' >&2
  exit 1
fi

: > "${MOCK_DOCKER_LOG}"
override_output=$(IMAGE=example/runner:custom "${PROJECT_ROOT}/cluster-config/images/python-runner/build-and-push.sh" --push)
[[ "${override_output}" == *'Done: example/runner:20990101.02 '* ]]
[[ "${override_output}" == *'Also pushed: example/runner:custom'* ]]
grep -Fq -- '--tag example/runner:latest --tag example/runner:20990101.02 --tag example/runner:custom --push' "${MOCK_DOCKER_LOG}"

local_output=$(IMAGE=example/runner:local "${PROJECT_ROOT}/cluster-config/images/python-runner/build-and-push.sh" --local)
[[ "${local_output}" == *'Done: example/runner:local '* ]]
[[ "${local_output}" != *'Also pushed:'* ]]
printf 'Python runner build output checks passed.\n'
