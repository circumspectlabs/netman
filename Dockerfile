FROM ubuntu:noble AS go-binaries

# Trick: export TARGETOS=linux
ARG TARGETOS # linux
# Trick: export TARGETARCH=$(dpkg --print-architecture)
ARG TARGETARCH # amd64 || arm64

ARG GO_VERSION=1.27.4
ARG GOTEMPLATE_VERSION=3.12.1
ARG GITSYNC_VERSION=4.8.1
ARG GOSU_VERSION=1.20

RUN DEBIAN_FRONTEND=noninteractive                       && \
    ln -snf /usr/share/zoneinfo/Etc/UTC /etc/localtime   && \
    apt-get update                                       && \
    apt-get install --no-install-recommends -y              \
        apt-transport-https ca-certificates lsb-release     \
        software-properties-common gnupg curl            && \
    apt-get install --no-install-recommends -y              \
        build-essential git gcc                          && \
    apt-get clean                                        && \
    apt-get autoclean                                    && \
    apt-get autoremove                                   && \
    rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# Golang
RUN curl -L https://go.dev/dl/go${GO_VERSION}.${TARGETOS}-${TARGETARCH}.tar.gz \
        | gzip -d                                           \
        | tar -xC /usr/local/                            && \
    for item in $(ls -1A /usr/local/go/bin); do             \
        ln -s /usr/local/go/bin/$item /usr/local/bin/$item; \
    done                                                 && \
    go version                                           && \
    rm -rf /tmp/* /var/tmp/*

# gotemplate
RUN cd /tmp                                              && \
    git clone --depth 1 --branch v${GOTEMPLATE_VERSION} https://github.com/coveooss/gotemplate && \
    cd gotemplate                                        && \
    go build -ldflags "-s -w" .                          && \
    strip -g -S -d --strip-debug ./gotemplate            && \
    chmod 755 ./gotemplate                               && \
    mv ./gotemplate /usr/local/bin/gotemplate            && \
    cd .. && rm -rf gotemplate

# gitsync
RUN cd /tmp                                  && \
    git clone --depth 1 --branch v${GITSYNC_VERSION} https://github.com/kubernetes/git-sync && \
    cd git-sync                              && \
    go build -ldflags "-s -w -X '$(cat go.mod | head -1 | awk '{print $2}')/pkg/version.VERSION=${GITSYNC_VERSION}'" . && \
    strip -g -S -d --strip-debug ./git-sync  && \
    mv ./git-sync /usr/local/bin/git-sync    && \
    chmod 0755 /usr/local/bin/git-sync       && \
    /usr/local/bin/git-sync --version        && \
    /usr/local/bin/git-sync --help

# gosu
RUN cd /tmp                                  && \
    git clone --depth 1 --branch ${GOSU_VERSION} https://github.com/tianon/gosu && \
    cd gosu                                  && \
    go build -ldflags "-s -w" .              && \
    strip -g -S -d --strip-debug ./gosu      && \
    mv ./gosu /usr/local/bin/gosu            && \
    chmod 0755 /usr/local/bin/gosu           && \
    /usr/local/bin/gosu --version            && \
    /usr/local/bin/gosu --help

FROM ubuntu:noble

# Trick: export TARGETOS=linux
ARG TARGETOS # linux
# Trick: export TARGETARCH=$(dpkg --print-architecture)
ARG TARGETARCH # amd64 || arm64

# Trick: alias ARG=export
ARG SOPS_VERSION=3.13.3
ARG CHISEL_VERSION=1.12.0
ARG PANGOLIN_VERSION=0.23.0
ARG TINI_VERSION=0.19.0
ARG XRAY_VERSION=26.11.9

RUN DEBIAN_FRONTEND=noninteractive                       && \
    ln -snf /usr/share/zoneinfo/Etc/UTC /etc/localtime   && \
    apt-get update                                       && \
    apt-get install --no-install-recommends -y              \
        bash                                                \
        bash-completion                                     \
        bsdmainutils                                        \
        ca-certificates                                     \
        curl                                                \
        file                                                \
        git                                                 \
        git-lfs                                             \
        gnupg                                               \
        iproute2                                            \
        iputils-*                                           \
        jq                                                  \
        less                                                \
        nano                                                \
        net-tools                                           \
        patch                                               \
        procps                                              \
        pv                                                  \
        python3                                             \
        python3-pip                                         \
        python3-venv                                        \
        socat                                               \
        ssh                                                 \
        sudo                                                \
        tmux                                                \
        tor                                                 \
        tree                                                \
        unzip                                               \
        uuid-runtime                                        \
        whois                                               \
        xxd                                                 \
        xz-utils                                            \
        zip                                                 \
        zstd                                             && \
    apt-get clean                                        && \
    apt-get autoclean                                    && \
    apt-get autoremove                                   && \
    rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# Python
RUN DEBIAN_FRONTEND=noninteractive                       && \
    apt-get update                                       && \
    apt-get install --no-install-recommends -y              \
        python3-filelock                                    \
        python3-path                                        \
        python3-requests                                    \
        python3-tqdm                                        \
        python3-yaml                                        \
        supervisor                                          \
        yq                                               && \
    apt-get clean                                        && \
    apt-get autoclean                                    && \
    apt-get autoremove                                   && \
    rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# Sops
RUN curl -Lo /usr/local/bin/sops https://github.com/getsops/sops/releases/download/v${SOPS_VERSION}/sops-v${SOPS_VERSION}.${TARGETOS}.${TARGETARCH} && \
    chmod +x /usr/local/bin/sops                         && \
    sops --version                                       && \
    sops completion bash                                   \
        > /etc/bash_completion.d/sops.bash

COPY --from=go-binaries /usr/local/bin/gotemplate /usr/local/bin/gotemplate
COPY --link --from=go-binaries /usr/local/bin/git-sync /usr/local/bin/git-sync
COPY --link --from=go-binaries /usr/local/bin/gosu /usr/local/bin/gosu

# chisel
RUN curl -fL "https://github.com/jpillora/chisel/releases/download/v${CHISEL_VERSION}/chisel_${CHISEL_VERSION}_${TARGETOS}_${TARGETARCH}.gz" \
        | gzip -d                                           \
        > /usr/local/bin/chisel                          && \
    chmod +x /usr/local/bin/chisel

# pangolin
RUN curl -fL "https://github.com/fosrl/cli/releases/download/${PANGOLIN_VERSION}/pangolin-cli_${TARGETOS}_${TARGETARCH}" \
    -o /usr/local/bin/pangolin                           && \
    chmod +x /usr/local/bin/pangolin                     && \
    (pangolin completion bash &>/dev/null)               && \
    (pangolin completion zsh &>/dev/null)                && \
    pangolin completion bash | sed -E '/^#/,$!d'            \
        > /etc/bash_completion.d/pangolin.bash

# tini
RUN curl -fL "https://github.com/krallin/tini/releases/download/v${TINI_VERSION}/tini-static-${TARGETARCH}" \
    -o /usr/local/bin/tini                               && \
    chmod +x /usr/local/bin/tini

# xray client
RUN cd /tmp                                              && \
    curl -fL "https://github.com/XTLS/Xray-core/releases/download/v${XRAY_VERSION}/Xray-${TARGETOS}-${TARGETARCH}-v8a.zip" \
        -o xray.zip                                      && \
    unzip xray.zip                                       && \
    chmod +x xray                                        && \
    mv xray /usr/local/bin/xray                          && \
    rm /tmp/*

COPY --chown=root:root --chmod=644 ./docker/.bashrc /etc/skel/.bashrc
COPY --link --chown=root:root --chmod=755 ./scripts/* /usr/local/bin/
COPY --link --chown=root:root --chmod=644 ./services/* /etc/supervisor/conf.d/

ENV ENTRYPOINTD=/etc/entrypoint.d

WORKDIR /workspace
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD []
