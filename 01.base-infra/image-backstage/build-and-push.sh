#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../config.sh"
source "${SCRIPT_DIR}/../../shared.sh"

BACKSTAGE_DIR="${BACKSTAGE_DIR:-${SCRIPT_DIR}/../../backstage-app/backstage}"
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

if [[ "${MODE}" == "push" ]]; then
  PLATFORM="${PLATFORM:-linux/amd64,linux/arm64}"
  IMAGE="${IMAGE:-${DOCKER_USER}/backstage:latest}"
else
  PLATFORM="${PLATFORM:-${HOST_PLATFORM}}"
  IMAGE="${IMAGE:-${DOCKER_USER}/backstage:local}"
fi

if [[ "${IMAGE##*/}" != *:* ]]; then
  SetError "IMAGE must include an explicit tag."
  exit 1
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

TAG_ARGS=(--tag "${IMAGE}")
OUTPUT_FLAG="--load"
if [[ "${MODE}" == "push" ]]; then
  VERSION="$(node -p 'require(process.argv[1]).version' "${BACKSTAGE_DIR}/backstage.json")"
  TAG_ARGS+=(--tag "${IMAGE%:*}:${VERSION}-$(date +%Y%m%d)")
  OUTPUT_FLAG="--push"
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
