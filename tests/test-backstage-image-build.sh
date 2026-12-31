#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
PLATFORM_ROOT="${PLATFORM_DIR:-${PROJECT_ROOT}/../local-k8s-platform}"
source "${PLATFORM_ROOT}/config.sh"
expected_repository="${DOCKER_USER}/backstage"
temp_dir=$(mktemp -d)
trap 'rm -rf "${temp_dir}"' EXIT
mkdir -p "${temp_dir}/bin" "${temp_dir}/app"
actual_app_dir="$(cd -- "${temp_dir}/app" && pwd -P)"
touch "${temp_dir}/app/backstage.json" "${temp_dir}/app/package.json"
ln -s "${temp_dir}/app" "${temp_dir}/app-link"

cat > "${temp_dir}/bin/docker" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${MOCK_DOCKER_LOG}"
EOF
cat > "${temp_dir}/bin/node" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *'process.versions.node'* ]]; then
  printf '%s\n' '22'
else
  printf '%s\n' "${MOCK_BACKSTAGE_VERSION:-1.48.0}"
fi
EOF
cat > "${temp_dir}/bin/yarn" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
cat > "${temp_dir}/bin/python3" <<'EOF'
#!/usr/bin/env bash
if [[ "${MOCK_TAG_FAILURE:-false}" == true ]]; then exit 1; fi
printf '%s.02\n' "$4"
EOF
cat > "${temp_dir}/bin/date" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' '20990101'
EOF
cat > "${temp_dir}/sitecustomize.py" <<'PY'
import io
import json
from urllib.parse import parse_qs, urlparse
import urllib.request


def fake_urlopen(request, timeout):
  query = parse_qs(urlparse(request.full_url).query)
  if query.get("name") not in (["1.48.0-20990101."], ["20990101."]):
    raise ValueError("unexpected tag query")
  if query.get("page") == ["2"]:
    result = {"results": [{"name": "1.48.0-20990101.03"}], "next": None}
  else:
    result = {
      "results": [
        {"name": "1.48.0-20990101.01"},
        {"name": "1.49.0-20990101.99"},
        {"name": "20990101.09"},
      ],
      "next": request.full_url + "&page=2",
    }
  return io.BytesIO(json.dumps(result).encode())


urllib.request.urlopen = fake_urlopen
PY
(
  export PYTHONPATH="${temp_dir}"
  source "${PROJECT_ROOT}/cluster-config/images/shared.sh"
  [[ "$(next_daily_tag example/backstage '1.48.0-20990101')" == '1.48.0-20990101.04' ]]
  [[ "$(next_daily_tag example/runner '20990101')" == '20990101.10' ]]
)
chmod +x "${temp_dir}/bin/"*
export PATH="${temp_dir}/bin:${PATH}"
export MOCK_DOCKER_LOG="${temp_dir}/docker.log"
export BACKSTAGE_DIR="${temp_dir}/app-link"
unset IMAGE PLATFORM

push_output=$("${PROJECT_ROOT}/cluster-config/images/backstage/build-and-push.sh" --push)
[[ "${push_output}" == *"Done: ${expected_repository}:1.48.0-20990101.02 (linux/amd64,linux/arm64, push)"* ]]
[[ "${push_output}" == *"Also pushed: ${expected_repository}:latest"* ]]
grep -Fq -- "--tag ${expected_repository}:latest --tag ${expected_repository}:1.48.0-20990101.02 --push ${actual_app_dir}" "${MOCK_DOCKER_LOG}"

: > "${MOCK_DOCKER_LOG}"
override_output=$(MOCK_BACKSTAGE_VERSION=1.49.1 IMAGE=example/backstage:custom "${PROJECT_ROOT}/cluster-config/images/backstage/build-and-push.sh" --push)
[[ "${override_output}" == *'Done: example/backstage:1.49.1-20990101.02 '* ]]
[[ "${override_output}" == *'Also pushed: example/backstage:custom'* ]]
grep -Fq -- "--tag example/backstage:latest --tag example/backstage:1.49.1-20990101.02 --tag example/backstage:custom --push ${actual_app_dir}" "${MOCK_DOCKER_LOG}"

local_output=$(IMAGE=example/backstage:local "${PROJECT_ROOT}/cluster-config/images/backstage/build-and-push.sh" --local)
[[ "${local_output}" == *'Done: example/backstage:local '* ]]
[[ "${local_output}" != *'Also pushed:'* ]]

: > "${MOCK_DOCKER_LOG}"
if MOCK_TAG_FAILURE=true "${PROJECT_ROOT}/cluster-config/images/backstage/build-and-push.sh" --push >/dev/null 2>&1; then
  printf 'A failed tag lookup was accepted.\n' >&2
  exit 1
fi
if grep -Fq 'buildx build' "${MOCK_DOCKER_LOG}"; then
  printf 'A failed tag lookup started a build.\n' >&2
  exit 1
fi
: > "${MOCK_DOCKER_LOG}"
if MOCK_BACKSTAGE_VERSION=undefined "${PROJECT_ROOT}/cluster-config/images/backstage/build-and-push.sh" --push >/dev/null 2>&1; then
  printf 'An invalid Backstage version was accepted.\n' >&2
  exit 1
fi
if grep -Fq 'buildx build' "${MOCK_DOCKER_LOG}"; then
  printf 'An invalid Backstage version started a build.\n' >&2
  exit 1
fi
printf 'Backstage image build output checks passed.\n'
