#!/usr/bin/env bash

##################################################################
# Global configuration
##################################################################

CLUSTER_NAME="backstage"
CONTEXT="kind-${CLUSTER_NAME}"

BACKSTAGE_CHART_VERSION="2.10.2"
BACKSTAGE_IMAGE_VERSION="1.42.0"

POSTGRESQL_CHART_VERSION="18.12.4"
CERT_MANAGER_VERSION="v1.19.2"
ARC_VERSION="0.15.1"
APP_REPO_NAME="python-app"

DOCKER_USER="roegema"
ACTIONS_RUNNER_IMAGE="actions-runner-custom:20261223.01"
LEGACY_ACTIONS_RUNNER_IMAGE="actions-runner-custom:20261218"

NS_BACKSTAGE="backstage"
NS_ARGOCD="argocd"
NS_NGINX="ingress-nginx"
NS_PYTHON="python"
NS_CM="cert-manager"
NS_ARS="actions-runner-system"
NS_ARC_RUNNERS="arc-runners"

# Disable after the python scale set has been tested.
KEEP_LEGACY_RUNNER="false"

BACKSTAGE_HOST="backstage.test.com"
ARGOCD_HOST="argocd.test.com"
PYTHON_APP_HOST="python-app.test.com"
BACKSTAGE_RELEASE="backstage"
POSTGRES_RELEASE="backstage-postgresql"

POSTGRES_SECRET="backstage-db"
GITHUB_SECRET="backstage-github"
GITHUB_AUTH_SECRET="backstage-github-auth"
