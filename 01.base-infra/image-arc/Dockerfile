# FROM ghcr.io/actions/actions-runner:latest

# USER root

# RUN apt-get update && \
#     apt-get install -y \
#       curl \
#       python3 \
#       python3-pip && \
#     rm -rf /var/lib/apt/lists/*

# # Install Go-based yq (static binary)
# RUN curl -sSL -o /usr/local/bin/yq \
#       https://github.com/mikefarah/yq/releases/latest/download/yq_linux_amd64 && \
#     chmod +x /usr/local/bin/yq

# USER runner

FROM roegema/actions-runner-custom:20260118

USER root

RUN apt-get update && \
  apt-get install -y \
  curl \
  python3 \
  python3-pip && \
  rm -rf /var/lib/apt/lists/*

# Install yq and argocd for the target architecture (the base image ships amd64 binaries)
ARG TARGETARCH
ARG YQ_VERSION=v4.50.1

RUN curl -fsSL \
  -o /usr/local/bin/yq \
  "https://github.com/mikefarah/yq/releases/download/${YQ_VERSION}/yq_linux_${TARGETARCH}" && \
  chmod +x /usr/local/bin/yq && \
  curl -fsSL \
  -o /usr/local/bin/argocd \
  "https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-${TARGETARCH}" && \
  chmod +x /usr/local/bin/argocd

USER runner
