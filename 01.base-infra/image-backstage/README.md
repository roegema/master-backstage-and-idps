# image-backstage

Build the Backstage application image using the application in `../../backstage-app/backstage` as the Docker build context. The image includes TechDocs tools and the production backend configuration.

## Prerequisites

- Docker with a running daemon and buildx.
- Node.js 22 or 24 and Yarn, as required by the Backstage application. Select a supported Node version before running the script; the application's `.nvmrc` currently specifies Node 18 and is not suitable.
- The Backstage application and its dependencies must be available locally. Yarn needs network access when dependencies are not cached.
- For multi-platform builds, buildx must be able to execute binaries for both target architectures.

The script runs `yarn install --immutable`, `yarn tsc`, and `yarn build:all` before building the image. This rebuilds the frontend and backend artifacts in the application directory.

## Build locally

```bash
cd 01.base-infra/image-backstage
./build-and-push.sh
```

The default mode (`--local`) builds for the host architecture, loads `${DOCKER_USER}/backstage:local` into Docker, and checks the native dependencies and MkDocs. `DOCKER_USER` comes from `../../config.sh`. These checks do not start Backstage or verify its database and external integrations.

## Build and push

```bash
./build-and-push.sh --push
```

This logs in to Docker Hub, builds for `linux/amd64` and `linux/arm64`, and pushes `${DOCKER_USER}/backstage:latest` and `${DOCKER_USER}/backstage:<backstage-version>-<YYYYMMDD>`. Repeated pushes on the same day overwrite the dated tag. Update the deployment's image tag separately; this script does not change or deploy it.

To push a specific tag instead of `latest`:

```bash
IMAGE=roegema/backstage:1.48.0-github-r04 ./build-and-push.sh --push
```

The version-and-date tag is also pushed when `IMAGE` is set. The example tag does not imply the image is identical to an earlier build.

## Configuration

| Variable | Default | Purpose |
| --- | --- | --- |
| `BACKSTAGE_DIR` | `../../backstage-app/backstage` | Application directory and Docker build context |
| `IMAGE` | `${DOCKER_USER}/backstage:local` or `${DOCKER_USER}/backstage:latest` | Image name and explicit tag |
| `BUILDER` | `backstage-image-builder` | Docker buildx builder name |
| `PLATFORM` | Host platform locally; `linux/amd64,linux/arm64` when pushing | Build target platforms; local loading supports one platform |

The application configuration and required runtime secrets must be supplied for the target environment. Do not bake secrets into the image.
