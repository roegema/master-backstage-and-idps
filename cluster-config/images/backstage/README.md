# Backstage Application Image

Build the Backstage application image using the project's `backstage-app/backstage` checkout as the Docker build context. The image includes TechDocs tools and the production backend configuration; it is not a GitHub Actions runner image. The builder resolves the application symlink before passing the context to Docker.

## Prerequisites

- Docker with a running daemon and buildx.
- Node.js 22 or 24 and Yarn, as required by the Backstage application. Select a supported Node version before running the script; the application's `.nvmrc` currently specifies Node 18 and is not suitable.
- The Backstage application and its dependencies must be available locally. Yarn needs network access when dependencies are not cached.
- For multi-platform builds, buildx must be able to execute binaries for both target architectures.
- For pushes, Python 3 and a publicly readable Docker Hub tags API for the image repository.

The script runs `yarn install --immutable`, `yarn tsc`, and `yarn build:all` before building the image. This rebuilds the frontend and backend artifacts in the application directory.

## Build locally

```bash
./cluster-config/images/backstage/build-and-push.sh --local
```

The default mode (`--local`) builds for the host architecture, loads `${DOCKER_USER}/backstage:local` into Docker, and checks the native dependencies and MkDocs. `DOCKER_USER` comes from the platform configuration. These checks do not start Backstage or verify its database and external integrations.

## Build and push

```bash
./cluster-config/images/backstage/build-and-push.sh --push
```

This logs in to Docker Hub, builds for `linux/amd64` and `linux/arm64`, and pushes `${DOCKER_USER}/backstage:latest` and a versioned daily serial tag such as `${DOCKER_USER}/backstage:1.48.0-20261228.01`. The version comes from the application's `backstage.json`; the script prints the new tag after the push. Run pushes one at a time to avoid concurrent builds choosing the same serial. Update `BSAPP_IMAGE_VERSION` in project `config.sh` and deploy the project to use the new tag; this script does not change the deployment.

To push an additional explicit tag alongside `latest` and the daily tag:

```bash
IMAGE=roegema/backstage:custom-tag ./cluster-config/images/backstage/build-and-push.sh --push
```

Avoid selecting an existing deployment tag: overwriting it can leave nodes running cached older images. The push mode does not run the local image tests.

## Configuration

| Variable | Default | Purpose |
| --- | --- | --- |
| `BACKSTAGE_DIR` | Project `backstage-app/backstage` checkout | Application directory and Docker build context |
| `IMAGE` | Local: `${DOCKER_USER}/backstage:local`; push: unset | Local image name and tag, or an additional explicit push tag |
| `BUILDER` | `backstage-image-builder` | Docker buildx builder name |
| `PLATFORM` | Host platform locally; `linux/amd64,linux/arm64` when pushing | Build target platforms; local loading supports one platform |
| `PLATFORM_DIR` | Sibling `local-k8s-platform` checkout | Shared platform configuration directory |

The application configuration and required runtime secrets must be supplied for the target environment. Do not bake secrets into the image.
