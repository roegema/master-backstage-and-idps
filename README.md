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
2. `01.base-infra/`: ingress-nginx, cert-manager, actions-runner-controller and the self-hosted runners. The runner image source is in `image-arc/`.
3. `02.argocd/`: ArgoCD (ingress on `argocd.test.com`), the python-app repository secret and the python-app Application.

Add `argocd.test.com` to `/etc/hosts` (pointing to `127.0.0.1`) to open ArgoCD in the browser.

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
