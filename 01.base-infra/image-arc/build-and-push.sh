#!/usr/bin/env bash
# Build the actions-runner-custom image. Default: load it into the local Docker daemon as :local.
# Usage: ./build-and-push.sh [--local|--push]
#   --local  (default) load the image into the local Docker daemon, tagged :local, and run the tests
#   --push   build linux/amd64 and linux/arm64 and push :latest and :YYYYMMDD to Docker Hub
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../config.sh"
source "${SCRIPT_DIR}/../../shared.sh"

IMAGE_NAME="${DOCKER_USER}/${ACTIONS_RUNNER_IMAGE%:*}"
BUILDER="${BUILDER:-runner-image-builder}"
MODE="local"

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
else
  IMAGE="${IMAGE:-${IMAGE_NAME}:latest}"
fi

# Push also gets a date tag (YYYYMMDD) next to latest; the local build keeps only :local.
TAG_ARGS=(--tag "${IMAGE}")
if [[ "${MODE}" == "push" ]]; then
  DATE_TAG="$(date +%Y%m%d)"
  TAG_ARGS+=(--tag "${IMAGE%:*}:${DATE_TAG}")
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

SetHeading "Building ${IMAGE} for ${PLATFORM} (${MODE})"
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
fi

SetInfo "Done: ${IMAGE} (${PLATFORM}, ${MODE})"
