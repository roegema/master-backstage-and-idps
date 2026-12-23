### Start and activate local kind cluster

```
docker start backstage-control-plane backstage-worker
kubectl config use-context kind-backstage
```

### Deploy the base infrastructure

Copy `secrets.sh.example` to `secrets.sh` and fill in `GITHUB_USER` and `GITHUB_TOKEN`, then run:

```
./manage-infra-devops.sh deploy     # kind cluster, then Terraform infra, then ArgoCD and python-app
./manage-infra-devops.sh plan       # plan the Terraform phases (cluster is still created if missing)
./manage-infra-devops.sh stop       # stop the kind nodes, keep all resources
./manage-infra-devops.sh undeploy   # destroy Terraform resources and delete the kind cluster
```

Phases (run in this order):

1. `00.kind/create-cluster.sh`: create or start the kind cluster and stop other kind clusters.
2. `01.base-infra/`: ingress-nginx, cert-manager, the ARC scale set controller and self-hosted runners. The runner image source is in `image-arc/`.
3. `02.argocd/`: ArgoCD (ingress on `argocd.test.com`), the python-app repository secret and the python-app Application.

Add `argocd.test.com` to `/etc/hosts` (pointing to `127.0.0.1`) to open ArgoCD in the browser.

### GitHub Actions runners

The `python` scale set is registered to `${GITHUB_USER}/${APP_REPO_NAME}` and uses the custom runner image based on the pinned official `ghcr.io/actions/actions-runner:2.339.1` image. The image includes Python, Docker CLI, `yq`, `argocd` and SonarScanner CLI. Docker builds run through a privileged, version-pinned `docker:29.10.2-dind` sidecar. The custom image uses the same fixed version tag (`2.339.1`), never `latest`; update the base and custom image tags together when publishing an upgrade. Its GitHub Actions jobs use `runs-on: python`. It maintains one idle runner and permits one runner at a time; adjust `min_runners` and `max_runners` in `01.base-infra/main.tf` if needed.

The DIND sidecar is privileged and allows workflows to control a Docker daemon. Use this runner only with trusted workflow code in an isolated cluster. SonarScanner CLI is included, but a SonarQube server and `SONAR_HOST_URL`/`SONAR_TOKEN` workflow secrets must be configured separately.

To add runners for other repositories, add entries to `local.runner_scale_sets` in `01.base-infra/main.tf`, each with a unique name, repository URL, image, secret name, and runner limits. The name is the value used by `runs-on`. The shared `arc-github` secret uses `GITHUB_TOKEN` and must have permission to register runners in each repository; alternatively, create a separate secret in `arc-runners` with a `github_token` key and reference its name. For repository runners, a GitHub App is recommended over a personal access token; a pre-created GitHub App secret can also be referenced. Terraform stores its managed secret in state, so protect the state files.

#### Migrating the legacy runner

1. Build and test the new multi-architecture image with `01.base-infra/image-arc/build-and-push.sh --push`. Keep `KEEP_LEGACY_RUNNER="true"` in `config.sh` and run `./manage-infra-devops.sh deploy`. This installs the new controller and scale set alongside the legacy runner; the legacy deployment retains its old image during this phase.
2. Commit and push the `python-app` workflow change to `runs-on: python`. Run a workflow and verify that the CD job succeeds, including `yq` and ArgoCD access. The workflow currently runs on changes under `src/`, `docs/`, or `mkdocs.yaml`.
3. Once verified, set `KEEP_LEGACY_RUNNER="false"` and deploy again to remove the legacy runner and controller. Do not remove the legacy runner while it is executing a job.

If the new runner fails, switch the workflow back to `runs-on: self-hosted` while the legacy runner is still enabled. Runner pods and their secrets live in `NS_ARC_RUNNERS`, separate from the controller namespace.

### Backstage

Run after `manage-infra-devops.sh deploy`, from the repo root:

```
./manage-infra-backstage.sh deploy     # secrets, PostgreSQL, then Backstage (backstage-app/setup-*.sh)
./manage-infra-backstage.sh verify     # run backstage-app/verify-platform.sh
./manage-infra-backstage.sh stop       # stop the kind nodes, keep all resources
./manage-infra-backstage.sh undeploy   # uninstall Backstage and PostgreSQL, delete the backstage namespace (incl. data)
./manage-infra-backstage.sh local      # start Backstage locally with Docker Compose (backstage-app/start-local-backstage.sh)
```

Add `backstage.test.com` to `/etc/hosts` (pointing to `127.0.0.1`) to open Backstage in the browser.

### Local HTTPS

Install mkcert once, then deploy the devops and Backstage environments:

Push the Python app chart's TLS change to its `main` branch first; Argo CD syncs that remote branch.

```bash
brew install mkcert
./manage-infra-devops.sh deploy
./manage-infra-backstage.sh deploy
./setup-local-tls.sh
```

The TLS setup trusts mkcert's local CA on macOS and creates the `local-dev-tls` Secret in the `argocd`, `python`, and `backstage` namespaces. Keep these local URLs in `/etc/hosts`:

```text
127.0.0.1 python-app.test.com argocd.test.com backstage.test.com
```

Open the sites over HTTPS. Firefox may need mkcert's root CA imported separately. Re-run `setup-local-tls.sh` after recreating the cluster or when renewing the local certificate.
