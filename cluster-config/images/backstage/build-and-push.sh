#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd -P)"
PLATFORM_ROOT="${PLATFORM_DIR:-${PROJECT_ROOT}/../local-k8s-platform}"
if [[ ! -f "${PLATFORM_ROOT}/config.sh" ]]; then
  printf 'ERROR: Platform configuration is unavailable.\n' >&2
  exit 1
fi
source "${PLATFORM_ROOT}/config.sh"
source "${PROJECT_ROOT}/config.sh"
source "${PROJECT_ROOT}/shared.sh"
source "${SCRIPT_DIR}/../shared.sh"

BACKSTAGE_DIR="${BACKSTAGE_DIR:-${PROJECT_ROOT}/backstage-app/backstage}"
BUILDER="${BUILDER:-backstage-image-builder}"
MODE="local"

for arg in "$@"; do
  case "${arg}" in
    --local) MODE="local" ;;
    --push) MODE="push" ;;
    -h|--help)
      printf 'Usage: %s [--local|--push]\n' "${0##*/}"
      printf '  --local  Build and load a local image (default)\n'
      printf '  --push   Build and push the image to Docker Hub\n'
      exit 0
      ;;
    *) SetError "unknown argument '${arg}'"; exit 1 ;;
  esac
done

for command in docker node yarn; do
  if ! command -v "${command}" >/dev/null 2>&1; then
    SetError "${command} is not installed or not in PATH."
    exit 1
  fi
done

if [[ ! -f "${BACKSTAGE_DIR}/backstage.json" || ! -f "${BACKSTAGE_DIR}/package.json" ]]; then
  SetError "Backstage application not found at '${BACKSTAGE_DIR}'. Set BACKSTAGE_DIR to its root."
  exit 1
fi
BACKSTAGE_DIR="$(cd -- "${BACKSTAGE_DIR}" && pwd -P)"

NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]')"
if [[ "${NODE_MAJOR}" != "22" && "${NODE_MAJOR}" != "24" ]]; then
  SetError "Backstage requires Node.js 22 or 24; found $(node --version)."
  exit 1
fi

if ! docker buildx version >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
  SetError "Docker buildx must be available and the Docker daemon must be running."
  exit 1
fi

case "$(uname -m)" in
  x86_64|amd64) HOST_PLATFORM="linux/amd64" ;;
  aarch64|arm64) HOST_PLATFORM="linux/arm64" ;;
  *) SetError "unsupported architecture '$(uname -m)'"; exit 1 ;;
esac

IMAGE_NAME="${DOCKER_USER}/backstage"
if [[ "${MODE}" == "local" ]]; then
  PLATFORM="${PLATFORM:-${HOST_PLATFORM}}"
  IMAGE="${IMAGE:-${IMAGE_NAME}:local}"
  if [[ "${IMAGE##*/}" != *:* ]]; then
    SetError "IMAGE must include an explicit tag."
    exit 1
  fi
  TAG_ARGS=(--tag "${IMAGE}")
  OUTPUT_FLAG="--load"
else
  PLATFORM="${PLATFORM:-linux/amd64,linux/arm64}"
  PUSH_IMAGE="${IMAGE:-}"
  if [[ -n "${PUSH_IMAGE}" ]]; then
    if [[ "${PUSH_IMAGE##*/}" != *:* || "${PUSH_IMAGE##*:}" == "latest" ]]; then
      SetError "The push image must have a fixed version tag, not 'latest'."
      exit 1
    fi
    IMAGE_NAME="${PUSH_IMAGE%:*}"
  fi
  if ! command -v python3 >/dev/null 2>&1; then
    SetError "python3 is required to determine the next daily Docker Hub tag."
    exit 1
  fi
  if ! BACKSTAGE_VERSION="$(node -p 'require(process.argv[1]).version' "${BACKSTAGE_DIR}/backstage.json")" ||
    [[ ! "${BACKSTAGE_VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z.-]+)?$ ]]; then
    SetError "A valid Backstage version is required in backstage.json."
    exit 1
  fi
  DATE_TAG="$(date +%Y%m%d)"
  if ! DAILY_TAG="$(next_daily_tag "${IMAGE_NAME}" "${BACKSTAGE_VERSION}-${DATE_TAG}")"; then
    SetError "Could not determine the next daily Docker Hub tag."
    exit 1
  fi
  TAG_ARGS=(--tag "${IMAGE_NAME}:latest" --tag "${IMAGE_NAME}:${DAILY_TAG}")
  if [[ -n "${PUSH_IMAGE}" && "${PUSH_IMAGE}" != "${IMAGE_NAME}:${DAILY_TAG}" ]]; then
    TAG_ARGS+=(--tag "${PUSH_IMAGE}")
  fi
  IMAGE="${IMAGE_NAME}:${DAILY_TAG}"
  OUTPUT_FLAG="--push"
fi

SetHeading "Building the Backstage application"
(
  cd "${BACKSTAGE_DIR}"
  yarn install --immutable
  yarn tsc
  yarn build:all
)

if ! docker buildx inspect "${BUILDER}" >/dev/null 2>&1; then
  SetInfo "Creating buildx builder '${BUILDER}'"
  docker buildx create --name "${BUILDER}" --driver docker-container >/dev/null
fi

if [[ "${MODE}" == "push" ]]; then
  SetInfo "Logging in to Docker Hub"
  docker login
fi

SetHeading "Building ${IMAGE} for ${PLATFORM} (${MODE})"
docker buildx build \
  --builder "${BUILDER}" \
  --platform "${PLATFORM}" \
  --file "${SCRIPT_DIR}/Dockerfile" \
  "${TAG_ARGS[@]}" \
  "${OUTPUT_FLAG}" \
  "${BACKSTAGE_DIR}"

if [[ "${MODE}" == "local" ]]; then
  SetHeading "Testing ${IMAGE}"
  docker run --rm --entrypoint node "${IMAGE}" -e 'require("isolated-vm"); require("better-sqlite3"); console.log("Native dependencies loaded successfully")'
  docker run --rm --entrypoint mkdocs "${IMAGE}" --version
fi

SetInfo "Done: ${IMAGE} (${PLATFORM}, ${MODE})"
if [[ "${MODE}" == "push" ]]; then
  SetInfo "Also pushed: ${IMAGE_NAME}:latest"
  if [[ -n "${PUSH_IMAGE}" && "${PUSH_IMAGE}" != "${IMAGE}" ]]; then
    SetInfo "Also pushed: ${PUSH_IMAGE}"
  fi
fi
