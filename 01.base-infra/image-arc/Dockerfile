FROM ghcr.io/actions/actions-runner:2.339.1

USER root

RUN apt-get update && \
  apt-get install -y \
  curl \
  python3 \
  python3-pip \
  unzip && \
  rm -rf /var/lib/apt/lists/*

# Install yq and argocd for the target architecture.
ARG TARGETARCH
ARG YQ_VERSION=v4.55.1
ARG ARGO_VERSION=v3.6.7
ARG SONAR_SCANNER_VERSION=8.5.0.16571

RUN curl -fsSL \
  -o /usr/local/bin/yq \
  "https://github.com/mikefarah/yq/releases/download/${YQ_VERSION}/yq_linux_${TARGETARCH}" && \
  chmod +x /usr/local/bin/yq

  RUN curl -fsSL \
  -o /usr/local/bin/argocd \
  "https://github.com/argoproj/argo-cd/releases/download/${ARGO_VERSION}/argocd-linux-${TARGETARCH}" && \
  chmod +x /usr/local/bin/argocd

RUN set -eux; \
  case "${TARGETARCH}" in \
    amd64) SONAR_ARCH="x64" ;; \
    arm64) SONAR_ARCH="aarch64" ;; \
    *) echo "Unsupported architecture: ${TARGETARCH}" >&2; exit 1 ;; \
  esac; \
  curl -fsSL \
    -o /tmp/sonar-scanner.zip \
    "https://binaries.sonarsource.com/Distribution/sonar-scanner-cli/sonar-scanner-cli-${SONAR_SCANNER_VERSION}-linux-${SONAR_ARCH}.zip"; \
  unzip -q /tmp/sonar-scanner.zip -d /opt; \
  ln -s "/opt/sonar-scanner-${SONAR_SCANNER_VERSION}-linux-${SONAR_ARCH}/bin/sonar-scanner" /usr/local/bin/sonar-scanner; \
  rm /tmp/sonar-scanner.zip

USER runner
