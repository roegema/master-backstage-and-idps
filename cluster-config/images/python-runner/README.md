# Python Runner Image

This Dockerfile defines an image for the project-owned `python` ARC scale set. It extends `ghcr.io/actions/actions-runner:2.339.1` with Python, `yq`, and the Argo CD CLI. The Python application's self-hosted CD job uses `yq` and `argocd`; its image-build job runs on a GitHub-hosted runner. SonarScanner is not installed by this Dockerfile. The currently deployed image may still contain older tools until an updated image is built and deployed.

The scale set runs `/home/runner/run.sh` and has a separate, privileged Docker-in-Docker sidecar. Workflow code can control that daemon, so use the runner only with trusted workflows in an isolated cluster.

## Configuration

The builder loads the platform and project `config.sh` files. The platform supplies `DOCKER_USER`; the project supplies `PYAPP_RUNNER_IMAGE`. `PLATFORM_DIR` can override the default platform checkout location. The project manager uses these same settings to render the scale-set image reference.

| Variable | Purpose |
| --- | --- |
| `IMAGE` | Override the local image name and tag. For pushes, explicitly set a repository and extra fixed tag. |
| `BUILDER` | Override the buildx builder name, which defaults to `runner-image-builder`. |
| `PLATFORM` | Override the target platform; local builds default to the host architecture and pushes to `linux/amd64,linux/arm64`. |

## Build And Test

Prerequisites are Docker with buildx, a running Docker daemon, and the platform and project configuration files. Run the builder from the project root:

```bash
./cluster-config/images/python-runner/build-and-push.sh --local
```

The default mode also builds and loads a local image without publishing it. It tests Python, `yq`, Docker, Buildx, the Argo CD CLI, and the runner entrypoint. A successful workflow run with this image has not yet been verified.

## Publish

The push mode builds for `linux/amd64` and `linux/arm64`, logs in to Docker Hub, and pushes `latest` and a daily serial tag. The final output shows the daily tag and any additional tags. It needs Python 3 and a publicly readable Docker Hub tags API for that repository. Run pushes one at a time to avoid choosing the same daily serial concurrently.

The configured `PYAPP_RUNNER_IMAGE` tag is not pushed by default. After publishing a new daily tag, update `PYAPP_RUNNER_IMAGE` in project `config.sh` and deploy the project to update the scale set. Setting `IMAGE` for a push explicitly adds that tag; avoid selecting an existing deployment tag, because nodes can retain a cached older image.

The `--push` mode does not run the local image tests. Verify the image before publishing it. The Dockerfile's runner base version and the project image tag are separate settings.
