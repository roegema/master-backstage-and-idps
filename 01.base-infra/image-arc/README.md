# image-arc — actions-runner-custom

Custom GitHub Actions runner image for the ARC scale sets in the Backstage cluster.
Base image: `ghcr.io/actions/actions-runner:2.339.1`, extended with Python, `yq`, `argocd` and SonarScanner CLI.

The official runner image and the custom image tag are pinned to `2.339.1`. SonarScanner CLI is pinned to `8.5.0.16571` and includes its own Java runtime. Build and push both `linux/amd64` and `linux/arm64` images to support the current arm64 kind cluster as well as amd64 deployments. The scale set starts the official runner at `/home/runner/run.sh`. Its Docker CLI uses a separate, version-pinned Docker-in-Docker sidecar (`docker:29.10.2-dind`) to run container builds.

## Files

- `Dockerfile`: the image definition.
- `build-and-push.sh`: builds the image with `docker buildx`. Default: loads it locally (`--local`). With `--push` it pushes to Docker Hub.

## Configuration

The script sources `../../config.sh`, which defines `DOCKER_USER` and `ACTIONS_RUNNER_IMAGE`. The repository name is `${DOCKER_USER}/` plus `ACTIONS_RUNNER_IMAGE` without its tag (`actions-runner-custom`).

Environment variables to override the defaults:

| Variable   | Default                        | Purpose                                  |
|------------|--------------------------------|------------------------------------------|
| `IMAGE`    | Configured fixed version tag with `--push`; `:local` with `--local` | Image name and tag |
| `BUILDER`  | `runner-image-builder`         | Name of the buildx builder               |

## Build and push

Only push after the local build and tests have passed.

Prerequisites: Docker is running, `docker buildx` and `python3` are available, and the Docker Hub repository's tags are publicly readable.

```bash
cd 01.base-infra/image-arc
./build-and-push.sh --push
```

This logs in to Docker Hub if needed, builds `linux/amd64` and `linux/arm64`, then pushes three tags for the same image:

- The fixed runner version configured in `ACTIONS_RUNNER_IMAGE` (currently `2.339.1`).
- `latest`.
- A daily serial tag, such as `20261223.01` for the first push that day or `20261223.04` for the fourth.

The script lists tags from Docker Hub and increments the highest serial for today's date. The image repository must be readable through the public Docker Hub tags API. Run pushes one at a time to avoid concurrent builds choosing the same serial.

Update the base image in `Dockerfile` and `ACTIONS_RUNNER_IMAGE` together when upgrading the runner version. The version tag keeps deployments explicit, while `latest` and the daily serial tag are convenient aliases.

## Build locally (default)

```bash
./build-and-push.sh
```

This is the default mode (same as `--local`). It loads the image into the local Docker daemon, tagged as `${DOCKER_USER}/actions-runner-custom:local`. It does not publish or create any registry tags.

## Test the image

```bash
docker run --rm --entrypoint python3 ${DOCKER_USER}/actions-runner-custom:local --version
docker run --rm --entrypoint yq ${DOCKER_USER}/actions-runner-custom:local --version
docker run --rm --entrypoint docker ${DOCKER_USER}/actions-runner-custom:local --version
docker run --rm --entrypoint sonar-scanner ${DOCKER_USER}/actions-runner-custom:local --version
docker run --rm --entrypoint /bin/bash ${DOCKER_USER}/actions-runner-custom:local -lc 'test -x /home/runner/run.sh'
```

Replace `${DOCKER_USER}` with the value from `config.sh` (currently `roegema`).

## Use in kind

Without pushing, you can load the image directly into the kind cluster:

```bash
kind load docker-image ${DOCKER_USER}/actions-runner-custom:local --name ${CLUSTER_NAME}
```

With a local image, set `ACTIONS_RUNNER_IMAGE="actions-runner-custom:local"` in `config.sh`, then run `01.base-infra/terraform-kind.sh apply` so the `python` scale set uses the local tag. The scale set uses `imagePullPolicy: IfNotPresent`. Its runner pod also needs to be able to pull the pinned DIND sidecar image. Restore the published tag afterwards.

The scale set gives the runner pod a privileged DIND sidecar and shares its Docker socket with the runner. This is required for Docker builds; it also means workflow code can control a privileged daemon. Use this only in a trusted, isolated cluster. The SonarScanner CLI is a client, not a SonarQube server; workflows must provide `SONAR_HOST_URL` and `SONAR_TOKEN` to analyze a project.

## Customize

Add extra tools to the `apt-get install` line or in an extra `RUN` step. Then build and push again. Runners pick up the new image after a restart or a new pod.
