ARG ALPINE_VERSION=3.24

FROM alpine:${ALPINE_VERSION} AS go-binaries

# Trick: export TARGETOS=linux
ARG TARGETOS # linux
# Trick: export TARGETARCH=$(dpkg --print-architecture)
ARG TARGETARCH # amd64 || arm64

# Trick: alias ARG=export
ARG GO_VERSION=1.27.4
ARG GOTEMPLATE_VERSION=3.12.1
ARG GITSYNC_VERSION=4.8.1
ARG GOSU_VERSION=1.20
ARG SOPS_VERSION=3.13.3
ARG CHISEL_VERSION=1.12.0
ARG PANGOLIN_VERSION=0.23.0
ARG TINI_VERSION=0.19.0
ARG XRAY_VERSION=26.11.9

# Fully static binaries: no cgo, no C toolchain, no libc dependency
ENV CGO_ENABLED=0

RUN apk add --no-cache      \
        binutils            \
        ca-certificates     \
        curl                \
        git                 \
        upx

# Golang
RUN curl -L https://go.dev/dl/go${GO_VERSION}.${TARGETOS}-${TARGETARCH}.tar.gz \
        | gzip -d                               \
        | tar -xC /usr/local/                && \
    for item in $(ls -1A /usr/local/go/bin); do \
        ln -s /usr/local/go/bin/$item           \
            /usr/local/bin/$item;               \
    done                                     && \
    go version

# gotemplate
RUN cd /tmp                                  && \
    git clone --depth 1 --branch v${GOTEMPLATE_VERSION} https://github.com/coveooss/gotemplate && \
    cd gotemplate                            && \
    go build -ldflags "-s -w" .              && \
    strip -g -S -d --strip-debug                \
        ./gotemplate                         && \
    chmod 755 ./gotemplate                   && \
    mv ./gotemplate                             \
        /usr/local/bin/gotemplate            && \
    upx /usr/local/bin/gotemplate --no-color -4

# gitsync
RUN cd /tmp                                  && \
    git clone --depth 1 --branch v${GITSYNC_VERSION} https://github.com/kubernetes/git-sync && \
    cd git-sync                              && \
    go build -ldflags "-s -w -X '$(cat go.mod | head -1 | awk '{print $2}')/pkg/version.VERSION=${GITSYNC_VERSION}'" . && \
    strip -g -S -d --strip-debug ./git-sync  && \
    mv ./git-sync /usr/local/bin/git-sync    && \
    chmod 0755 /usr/local/bin/git-sync       && \
    /usr/local/bin/git-sync --version        && \
    /usr/local/bin/git-sync --help           && \
    upx /usr/local/bin/git-sync --no-color -4

# gosu
RUN cd /tmp                                  && \
    git clone --depth 1 --branch ${GOSU_VERSION} https://github.com/tianon/gosu && \
    cd gosu                                  && \
    go build -ldflags "-s -w" .              && \
    strip -g -S -d --strip-debug ./gosu      && \
    mv ./gosu /usr/local/bin/gosu            && \
    chmod 0755 /usr/local/bin/gosu           && \
    /usr/local/bin/gosu --version            && \
    /usr/local/bin/gosu --help               && \
    upx /usr/local/bin/gosu --no-color -4

# Sops
RUN curl -L https://github.com/getsops/sops/releases/download/v${SOPS_VERSION}/sops-v${SOPS_VERSION}.${TARGETOS}.${TARGETARCH} \
        -o /usr/local/bin/sops               && \
    chmod +x /usr/local/bin/sops             && \
    sops --version                           && \
    upx /usr/local/bin/sops --no-color -4

        # chisel
RUN curl -fL "https://github.com/jpillora/chisel/releases/download/v${CHISEL_VERSION}/chisel_${CHISEL_VERSION}_${TARGETOS}_${TARGETARCH}.gz" \
        | gzip -d                               \
        > /usr/local/bin/chisel              && \
    chmod +x /usr/local/bin/chisel           && \
    upx /usr/local/bin/chisel --no-color -4

# pangolin
RUN curl -fL "https://github.com/fosrl/cli/releases/download/${PANGOLIN_VERSION}/pangolin-cli_${TARGETOS}_${TARGETARCH}" \
    -o /usr/local/bin/pangolin               && \
    chmod +x /usr/local/bin/pangolin         && \
    upx /usr/local/bin/pangolin --no-color -4

# tini
RUN curl -fL "https://github.com/krallin/tini/releases/download/v${TINI_VERSION}/tini-static-${TARGETARCH}" \
    -o /usr/local/bin/tini                   && \
    chmod +x /usr/local/bin/tini             && \
    upx /usr/local/bin/tini --no-color -4

# xray client
RUN case "${TARGETARCH}" in                     \
        amd64) xrayarch="64" ;;                 \
        arm64) xrayarch="arm64-v8a" ;;          \
        *) echo "unsupported TARGETARCH: ${TARGETARCH}"; exit 1 ;; \
    esac                                     && \
    cd /tmp                                  && \
    curl -fL "https://github.com/XTLS/Xray-core/releases/download/v${XRAY_VERSION}/Xray-${TARGETOS}-${xrayarch}.zip" \
        -o xray.zip                          && \
    unzip xray.zip                           && \
    chmod +x xray                            && \
    mv xray /usr/local/bin/xray              && \
    upx /usr/local/bin/xray --no-color -4

FROM alpine:${ALPINE_VERSION}

# Trick: export TARGETOS=linux
ARG TARGETOS # linux
# Trick: export TARGETARCH=$(dpkg --print-architecture)
ARG TARGETARCH # amd64 || arm64

RUN apk add --no-cache                          \
        bash                                    \
        ca-certificates                         \
        coreutils                               \
        curl                                    \
        dante-server                            \
        file                                    \
        findutils                               \
        git                                     \
        git-lfs                                 \
        gnupg                                   \
        iproute2                                \
        iputils                                 \
        jq                                      \
        less                                    \
        nano                                    \
        ncurses                                 \
        net-tools                               \
        openssh                                 \
        openssl                                 \
        patch                                   \
        procps                                  \
        py3-pip                                 \
        python3                                 \
        socat                                   \
        sudo                                    \
        tmux                                    \
        tor                                     \
        tree                                    \
        tzdata                                  \
        unzip                                   \
        util-linux-misc                         \
        uuidgen                                 \
        whois                                   \
        xxd                                     \
        xz                                      \
        zip                                     \
        zstd                                 && \
    ln -snf /usr/share/zoneinfo/Etc/UTC         \
        /etc/localtime

# Python
RUN apk add --no-cache                          \
        py3-argcomplete                         \
        py3-filelock                            \
        py3-path                                \
        py3-requests                            \
        py3-tqdm                                \
        py3-tomlkit                             \
        py3-xmltodict                           \
        py3-yaml                                \
        supervisor                           && \
    mkdir -p /var/log/supervisor             && \
    ln -snf /etc/supervisor/supervisord.conf    \
        /etc/supervisord.conf                && \
    mkdir -p /etc/supervisor/conf.d

COPY --from=go-binaries /usr/local/bin/gotemplate /usr/local/bin/gotemplate
COPY --link --from=go-binaries /usr/local/bin/git-sync /usr/local/bin/git-sync
COPY --link --from=go-binaries /usr/local/bin/gosu /usr/local/bin/gosu
COPY --from=go-binaries /usr/local/bin/sops /usr/local/bin/sops
COPY --from=go-binaries /usr/local/bin/chisel /usr/local/bin/chisel
COPY --link --from=go-binaries /usr/local/bin/pangolin /usr/local/bin/pangolin
COPY --link --from=go-binaries /usr/local/bin/tini /usr/local/bin/tini
COPY --from=go-binaries /usr/local/bin/xray /usr/local/bin/xray

COPY --chown=root:root --chmod=644 ./docker/.bashrc /etc/skel/.bashrc
COPY --link --chown=root:root --chmod=644 ./docker/.bashrc /root/.bashrc
COPY --link --chown=root:root --chmod=644 ./docker/supervisord.conf /etc/supervisor/supervisord.conf
COPY --link --chown=root:root --chmod=755 ./scripts/* /usr/local/bin/
COPY --link --chown=root:root --chmod=644 ./services/* /etc/supervisor/conf.d/

ENV ENTRYPOINTD=/etc/entrypoint.d

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD []
