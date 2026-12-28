### Repository layout

This project and its applications are separate Git checkouts. Local scripts use two levels of symbolic links: `local-k8s-platform/master-backstage-and-idps` points to this project checkout, and this checkout contains links named `python-app`, `backstage-app`, `backstage-software-templates`, and `platform-apps` to the corresponding application checkouts. The targets can be sibling directories outside the platform checkout.

Preserve these logical paths and check the required link targets before running scripts. These local links are ignored by Git and must be recreated separately after cloning. Argo CD uses remote Git URLs, not the local links.

### Shared platform and Python project

First deploy `../local-k8s-platform/manage-base-cluster.sh deploy`. This project manager uses the existing `kind-devops` cluster, Argo CD, Traefik, and ARC controller; it never creates, stops, or deletes the shared cluster. The project is disabled by default in platform `config.sh`; the platform manager supports `deploy --with-project backstage` and `plan --with-project backstage` to select it for one invocation.

Configure the shared GitHub and Docker account names and optional shared local `GITHUB_TOKEN` at platform level. Provide the project-specific `PYAPP_GITHUB_TOKEN_RUNNER` in this repository's ignored `secrets.sh` using `secrets.sh.example` as a reference. The runner token must be allowed to register runners for the Python repository. The Backstage application uses `BSAPP_GITHUB_TOKEN` for GitHub integration, falling back to the shared `GITHUB_TOKEN` if unset or empty. `BSAPP_GITHUB_TOKEN_RUNNER` is reserved for a future Backstage runner and is not used by the current deployment. The PostgreSQL user and database name are configured in this project's `config.sh`; older entries in its `secrets.sh` still override those settings. Do not copy project runner credentials into the platform repo. The manager loads platform config, secrets, and shared helpers first, then the project's files; project values take precedence except the protected platform directory, cluster name, context, and shared GitHub/Docker account variables. Legacy duplicates in an existing project `secrets.sh` are preserved but ignored in this shared-platform flow.

```bash
./manage-project-cluster.sh plan
./manage-project-cluster.sh deploy
./manage-project-cluster.sh undeploy
```

`plan` compares the two project Argo CD Applications without creating project credentials or certificates. `deploy` applies the Python app and runner scale set, with a project-owned TLS secret and runner secret. It reuses the TLS certificate if it is trusted, matches the hostname, and has at least 30 days remaining. `undeploy` removes the project Applications and their Argo-managed resources, plus selected secrets matching both their configured names and the project ownership label, but retains the namespaces, PostgreSQL credential, any PVCs, the base cluster, and shared services. `stop` is not supported; use the platform manager to stop the cluster. `jq`, `kubectl`, `mkcert`, and `openssl` are required for project deploy.

### GitHub Actions runners

The project-owned `python` scale set registers against the Python repository and uses the image configured by `DOCKER_USER` and `ACTIONS_RUNNER_IMAGE`. Docker builds run through the project-configured privileged Docker-in-Docker sidecar. The existing GitHub Actions workflow uses `runs-on: python`. The scale set maintains one idle runner and permits one runner at a time; its Application and settings live in `cluster-config/`. The chart version defaults to the shared ARC controller chart version.

The DIND sidecar is privileged and allows workflows to control a Docker daemon. Use this runner only with trusted workflow code in an isolated cluster. SonarScanner CLI is included, but a SonarQube server and `SONAR_HOST_URL`/`SONAR_TOKEN` workflow secrets must be configured separately.

The runner credential is stored in a project-owned Kubernetes Secret in `arc-python`, not in Terraform state. `cluster-config/` also contains the Python Argo CD Application, whose Helm overrides select Traefik and the project TLS secret without changing the app repository. The Python workflow's GitHub Actions secrets, including its Argo CD credentials, must be configured separately in GitHub; runner registration alone does not verify the workflow.

#### Legacy runner migration

Historical `01.base-infra/` and `02.argocd/` configurations and their state are preserved for rollback, but the new project manager does not invoke them. Do not destroy the old cluster or its state until migration and an actual workflow run have been verified.

### Backstage

Backstage/PostgreSQL is not yet integrated with the shared cluster. The following legacy commands target the old project setup and must not be used to manage `kind-devops`:

```
./manage-infra-backstage.sh deploy     # secrets, PostgreSQL, then Backstage (backstage-app/setup-*.sh)
./manage-infra-backstage.sh verify     # run backstage-app/verify-platform.sh
./manage-infra-backstage.sh stop       # stop the kind nodes, keep all resources
./manage-infra-backstage.sh undeploy   # uninstall Backstage and PostgreSQL, delete the backstage namespace (incl. data)
./manage-infra-backstage.sh local      # start Backstage locally with Docker Compose (backstage-app/start-local-backstage.sh)
```

Add `backstage.test.com` to `/etc/hosts` (pointing to `127.0.0.1`) to open Backstage in the browser.

### Local HTTPS

The project deploy uses mkcert's system trust store and creates a project-owned TLS Secret in the Python namespace. Keep the local URLs in `/etc/hosts`:

```text
127.0.0.1 python-app.test.com argocd.test.com backstage.test.com
```

Open the sites over HTTPS. Firefox may need mkcert's root CA imported separately. Re-run the project deploy after recreating the cluster or when renewing the Python certificate. The legacy `setup-local-tls.sh` is not part of this shared-platform flow.
