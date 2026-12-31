#!/usr/bin/env bash

# Shared project settings
BACKSTAGE_PROJECT_OWNER="backstage-project"

# Python application and runner
PYAPP_REPO_NAME="python-app"
PYAPP_NAMESPACE="python"
PYAPP_HOST="python-app.test.com"
PYAPP_RUNNER_NAMESPACE="arc-python"
PYAPP_RUNNER_SECRET="backstage-python-runner-github"
PYAPP_TLS_SECRET="backstage-python-tls"
PYAPP_RUNNER_NAME="python"
PYAPP_RUNNER_CHART_VERSION="${ARC_CONTROLLER_CHART_VERSION:-0.15.1}"
PYAPP_RUNNER_DIND_IMAGE="docker:29.10.2-dind"
# PYAPP_RUNNER_IMAGE="actions-runner-custom:20261223.01"
PYAPP_RUNNER_IMAGE="actions-runner-custom:20261228.01"

# Backstage and PostgreSQL
BSAPP_NAMESPACE="backstage"
BSAPP_HOST="backstage.test.com"
BSAPP_CHART_VERSION="2.10.2"
# BSAPP_IMAGE_VERSION="1.48.0-github-r03"
# BSAPP_IMAGE_VERSION="1.48.0-20261222"
BSAPP_IMAGE_VERSION="1.48.0-20261231.01"
BSAPP_POSTGRESQL_CHART_VERSION="18.12.4"
BSAPP_POSTGRES_IMAGE_DIGEST="sha256:ba3a722cc92ac9117df59b3253734667e805fab90b01f4df50368f7964d44567"
BSAPP_STORAGE_CLASS="local-path"
BSAPP_DATABASE_USER="backstage"
BSAPP_DATABASE_NAME="backstage"
BSAPP_POSTGRES_PORT="5432"
BSAPP_RELEASE="backstage"
BSAPP_POSTGRES_RELEASE="backstage-postgresql"
BSAPP_DB_SECRET="backstage-db"
BSAPP_GITHUB_SECRET="backstage-github"
BSAPP_GITHUB_AUTH_SECRET="backstage-github-auth"
BSAPP_TLS_SECRET="backstage-project-tls"
