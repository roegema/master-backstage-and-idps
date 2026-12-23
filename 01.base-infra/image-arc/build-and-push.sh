#!/usr/bin/env bash
# Build the actions-runner-custom image. Default: load it into the local Docker daemon as :local.
# Usage: ./build-and-push.sh [--local|--push]
#   --local  (default) load the image into the local Docker daemon, tagged :local, and run the tests
#   --push   build linux/amd64 and linux/arm64 and push version, latest, and daily serial tags
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../config.sh"
source "${SCRIPT_DIR}/../../shared.sh"

IMAGE_NAME="${DOCKER_USER}/${ACTIONS_RUNNER_IMAGE%:*}"
VERSIONED_IMAGE="${DOCKER_USER}/${ACTIONS_RUNNER_IMAGE}"
BUILDER="${BUILDER:-runner-image-builder}"
MODE="local"

next_daily_tag() {
  local image_name="$1"
  local date_tag="$2"
  local namespace="${image_name%%/*}"
  local repository="${image_name#*/}"

  if [[ "${namespace}" == "${image_name}" || "${repository}" == */* ]]; then
    SetError "Expected a Docker Hub image name in namespace/repository format: '${image_name}'."
    return 1
  fi

  python3 - "${namespace}" "${repository}" "${date_tag}" <<'PY'
import json
import re
import sys
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, quote
from urllib.request import Request, urlopen

namespace, repository, date_tag = sys.argv[1:]
url = (
    "https://hub.docker.com/v2/namespaces/"
    f"{quote(namespace, safe='')}/repositories/{quote(repository, safe='')}/tags"
)
query = urlencode({"page_size": 100, "name": f"{date_tag}."})
url = f"{url}?{query}"
tag_pattern = re.compile(rf"^{re.escape(date_tag)}\.(\d+)$")
serials = []

try:
    while url:
        request = Request(url, headers={"User-Agent": "actions-runner-image-build"})
        with urlopen(request, timeout=30) as response:
            page = json.load(response)
        if not isinstance(page, dict) or not isinstance(page.get("results"), list):
            raise ValueError("Docker Hub returned an unexpected tags response")
        for result in page["results"]:
            match = tag_pattern.fullmatch(result.get("name", ""))
            if match:
                serials.append(int(match.group(1)))
        url = page.get("next")
except (HTTPError, URLError, TimeoutError, json.JSONDecodeError, ValueError) as error:
    print(f"Could not list Docker Hub tags: {error}", file=sys.stderr)
    sys.exit(1)

print(f"{date_tag}.{max(serials, default=0) + 1:02d}")
PY
}

for arg in "$@"; do
  case "${arg}" in
    --local) MODE="local" ;;
    --push) MODE="push" ;;
    -h|--help)
      sed -n '2,5p' "${BASH_SOURCE[0]}"
      exit 0
      ;;
    *)
      SetError "unknown argument '${arg}'"
      exit 1
      ;;
  esac
done

# Detect the host architecture so --local builds for the machine it runs on.
ARCH="$(uname -m)"
case "${ARCH}" in
  x86_64|amd64)   HOST_PLATFORM="linux/amd64" ;;
  aarch64|arm64)  HOST_PLATFORM="linux/arm64" ;;
  *)
    SetError "unsupported architecture '${ARCH}'"
    exit 1
    ;;
esac

if [[ "${MODE}" == "push" ]]; then
  # Push always builds both platforms; --local defaults to the host platform.
  PLATFORM="${PLATFORM:-linux/amd64,linux/arm64}"
else
  PLATFORM="${PLATFORM:-${HOST_PLATFORM}}"
fi

if [[ "${MODE}" == "local" ]]; then
  IMAGE="${IMAGE:-${IMAGE_NAME}:local}"
  TAG_ARGS=(--tag "${IMAGE}")
else
  IMAGE="${IMAGE:-${VERSIONED_IMAGE}}"
  if [[ "${IMAGE}" != *:* || "${IMAGE##*:}" == "latest" ]]; then
    SetError "The push image must have a fixed version tag, not 'latest'."
    exit 1
  fi
  if ! command -v python3 >/dev/null 2>&1; then
    SetError "python3 is required to determine the next daily Docker Hub tag."
    exit 1
  fi

  IMAGE_NAME="${IMAGE%:*}"
  DATE_TAG="$(date +%Y%m%d)"
  if ! DAILY_TAG="$(next_daily_tag "${IMAGE_NAME}" "${DATE_TAG}")"; then
    SetError "Could not determine the next daily Docker Hub tag."
    exit 1
  fi

  TAG_ARGS=(
    --tag "${IMAGE}"
    --tag "${IMAGE_NAME}:latest"
    --tag "${IMAGE_NAME}:${DAILY_TAG}"
  )
fi

if ! command -v docker >/dev/null 2>&1; then
  SetError "docker is not installed or not in PATH."
  exit 1
fi

if ! docker buildx version >/dev/null 2>&1; then
  SetError "docker buildx is not available."
  exit 1
fi

if ! docker info >/dev/null 2>&1; then
  SetError "Docker daemon is not running."
  exit 1
fi

if ! docker buildx inspect "${BUILDER}" >/dev/null 2>&1; then
  SetInfo "Creating buildx builder '${BUILDER}'"
  docker buildx create --name "${BUILDER}" --driver docker-container >/dev/null
fi

if [[ "${MODE}" == "push" ]]; then
  SetInfo "Logging in to Docker Hub (skipped if already logged in)"
  docker login >/dev/null 2>&1 || docker login
fi

OUTPUT_FLAG="--push"
if [[ "${MODE}" == "local" ]]; then
  OUTPUT_FLAG="--load"
fi

if [[ "${MODE}" == "push" ]]; then
  SetHeading "Building ${IMAGE_NAME} for ${PLATFORM} (${MODE}); tags: ${IMAGE##*:}, latest, ${DAILY_TAG}"
else
  SetHeading "Building ${IMAGE} for ${PLATFORM} (${MODE})"
fi

docker buildx build \
  --builder "${BUILDER}" \
  --platform "${PLATFORM}" \
  "${TAG_ARGS[@]}" \
  "${OUTPUT_FLAG}" \
  "${SCRIPT_DIR}"

if [[ "${MODE}" == "local" ]]; then
  SetHeading "Testing ${IMAGE}"
  SetComment "Show Python version"
  # The base image uses ENTRYPOINT ["/bin/bash", "-c"], which swallows the arguments, so override it.
  docker run --rm --entrypoint python3 "${IMAGE}" --version
  SetComment "Show yq version"
  docker run --rm --entrypoint yq "${IMAGE}" --version
  SetComment "Show Docker client version"
  docker run --rm --entrypoint docker "${IMAGE}" --version
  SetComment "Show Docker Buildx version"
  docker run --rm --entrypoint docker "${IMAGE}" buildx version
  SetComment "Show SonarScanner version"
  docker run --rm --entrypoint sonar-scanner "${IMAGE}" --version
  SetComment "Check the ARC runner entrypoint"
  docker run --rm --entrypoint /bin/bash "${IMAGE}" -lc 'test -x /home/runner/run.sh'
fi

SetInfo "Done: ${IMAGE} (${PLATFORM}, ${MODE})"
