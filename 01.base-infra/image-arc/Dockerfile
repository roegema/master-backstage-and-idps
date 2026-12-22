FROM roegema/actions-runner-custom:20260118
# FROM ghcr.io/actions/actions-runner:2.331.0

USER root

RUN apt-get update && \
  apt-get install -y \
  curl \
  python3 \
  python3-pip && \
  rm -rf /var/lib/apt/lists/*

# Install yq and argocd for the target architecture (the base image ships amd64 binaries)
ARG TARGETARCH
ARG YQ_VERSION=v4.55.1
ARG ARGO_VERSION=v3.6.7

RUN curl -fsSL \
  -o /usr/local/bin/yq \
  "https://github.com/mikefarah/yq/releases/download/${YQ_VERSION}/yq_linux_${TARGETARCH}" && \
  chmod +x /usr/local/bin/yq
RUN curl -fsSL \
  -o /usr/local/bin/argocd \
  "https://github.com/argoproj/argo-cd/releases/download/${ARGO_VERSION}/argocd-linux-${TARGETARCH}" && \
  chmod +x /usr/local/bin/argocd

USER runner
