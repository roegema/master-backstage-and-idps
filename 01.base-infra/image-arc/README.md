# image-arc — actions-runner-custom

Custom GitHub Actions runner image for the self-hosted runners in the Backstage cluster.
Base image: `ghcr.io/actions/actions-runner:latest`, extended with `curl`, `python3`, `python3-pip` and `yq`.

The image is built for `linux/amd64` only. Other architectures are not supported: an arm64 build restarts in the cluster, while amd64 starts directly.

## Files

- `Dockerfile`: the image definition.
- `build-and-push.sh`: builds the image with `docker buildx`. Default: loads it locally (`--local`). With `--push` it pushes to Docker Hub.

## Configuration

The script sources `../../config.sh`, which defines `DOCKER_USER` and `ACTIONS_RUNNER_IMAGE`. The repository name is `${DOCKER_USER}/` plus `ACTIONS_RUNNER_IMAGE` without its tag (`actions-runner-custom`).

Environment variables to override the defaults:

| Variable   | Default                        | Purpose                                  |
|------------|--------------------------------|------------------------------------------|
| `IMAGE`    | `${DOCKER_USER}/actions-runner-custom:latest` (`:local` with `--local`) | Primary image name and tag     |
| `BUILDER`  | `runner-image-builder`         | Name of the buildx builder               |

## Build and push

Only push after the local build and tests have passed.

Prerequisites: Docker is running and `docker buildx` is available.

```bash
cd 01.base-infra/image-arc
./build-and-push.sh --push
```

This logs in to Docker Hub if needed, creates the buildx builder if it does not exist, builds `linux/amd64`, and pushes two tags:

- `${DOCKER_USER}/actions-runner-custom:latest`
- `${DOCKER_USER}/actions-runner-custom:YYYYMMDD` (the build date, for example `20261218`)

## Build locally (default)

```bash
./build-and-push.sh
```

This is the default mode (same as `--local`). It loads the image into the local Docker daemon, tagged as `${DOCKER_USER}/actions-runner-custom:local`. The `latest` and date tags are only used with `--push`. The script then runs `python3 --version` and `yq --version` in the image.

## Test the image

```bash
docker run --rm ${DOCKER_USER}/actions-runner-custom:local python3 --version
docker run --rm --entrypoint yq ${DOCKER_USER}/actions-runner-custom:local --version
```

Replace `${DOCKER_USER}` with the value from `config.sh` (currently `roegema`).

## Use in kind

Without pushing, you can load the image directly into the kind cluster:

```bash
kind load docker-image ${DOCKER_USER}/actions-runner-custom:local --name ${CLUSTER_NAME}
```

With a local image, set `ACTIONS_RUNNER_IMAGE="actions-runner-custom:local"` in `config.sh`, then run `01.base-infra/terraform-kind.sh apply` so the `RunnerDeployment` uses the local tag. Change it back to `:latest` afterwards. The `RunnerDeployment` needs `imagePullPolicy: IfNotPresent` (or `Never`) to use a local image.

## Platform

The image is amd64 only. The `Dockerfile` downloads the `yq_linux_amd64` binary, and both modes build with `--platform linux/amd64`. Do not add other platforms.

## Customize

Add extra tools to the `apt-get install` line or in an extra `RUN` step. Then build and push again. Runners pick up the new image after a restart or a new pod.
