ARG ALPINE_VERSION=3.24

FROM alpine:${ALPINE_VERSION} AS go-binaries

# Trick: export TARGETOS=linux
ARG TARGETOS # linux
# Trick: export TARGETARCH=$(apk --print-arch | sed 's/x86_64/amd64/; s/aarch64/arm64/; s/^x86$/386/; s/^armv6$/arm\/v6/; s/^armv7$/arm\/v7/')
ARG TARGETARCH # amd64 || arm64 || arm/v6 || arm/v7 || 386 || ppc64le || riscv64 || s390x
# Trick: export TARGETVARIANT=$(apk --print-arch | sed 's/armv7/v7/; s/armhf/v6/')
ARG TARGETVARIANT # "" || v6 || v7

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
ARG GOST_VERSION=3.3.3

# Fully static binaries: no cgo, no C toolchain, no libc dependency
ENV CGO_ENABLED=0

RUN apk add --no-cache                          \
        binutils                                \
        ca-certificates                         \
        curl                                    \
        gcc                                     \
        git                                     \
        musl-dev                             && \
    ( if apk add --no-cache upx 2>/dev/null; then \
        printf '%s\n' '#!/bin/sh'               \
            'upx --no-color -4 "$@" || echo "pack: upx failed for $*, keeping the binary as is" >&2' \
            > /usr/local/bin/pack;              \
    else                                        \
        printf '%s\n' '#!/bin/sh'               \
            '# no upx on this platform, keep the binary as is' \
            'exit 0'                            \
            > /usr/local/bin/pack;              \
    fi )                                     && \
    chmod +x /usr/local/bin/pack

# Golang
RUN case "${TARGETARCH%%/*}" in                 \
        arm) goarch="armv6l" ;;                 \
        *) goarch="${TARGETARCH%%/*}" ;;        \
    esac                                     && \
    curl -L https://go.dev/dl/go${GO_VERSION}.${TARGETOS}-${goarch}.tar.gz \
        | gzip -d                               \
        | tar -xC /usr/local/                && \
    for item in $(ls -1A /usr/local/go/bin); do \
        ln -s /usr/local/go/bin/$item           \
            /usr/local/bin/$item;               \
    done                                     && \
    go version

# gotemplate (on 32-bit targets two in-place patches are applied: the
# vendored multilogger v0.6.0 compares int(DisabledLevel) and extra_math.go
# exposes math.MaxUint32 as an interface{} value, both overflow the 32-bit
# int and do not compile; retyping keeps the semantics, 64-bit targets
# build the pristine source)
RUN cd /tmp                                  && \
    git clone --depth 1 --branch v${GOTEMPLATE_VERSION} https://github.com/coveooss/gotemplate && \
    cd gotemplate                            && \
    case "${TARGETARCH}${TARGETVARIANT:+/${TARGETVARIANT}}" in \
        386|arm|arm/*)                          \
            go mod vendor                    && \
            sed -i 's/levelNum == int(DisabledLevel)/logrus.Level(levelNum) == DisabledLevel/' \
                vendor/github.com/coveooss/multilogger/level.go && \
            sed -i 's/math\.MaxUint32,/uint(math.MaxUint32),/' \
                template/extra_math.go ;;       \
    esac                                     && \
    go build -ldflags "-s -w -X 'main.version=${GOTEMPLATE_VERSION}'" . && \
    strip -g -S -d --strip-debug                \
        ./gotemplate                         && \
    chmod 755 ./gotemplate                   && \
    mv ./gotemplate                             \
        /usr/local/bin/gotemplate            && \
    pack /usr/local/bin/gotemplate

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
    pack /usr/local/bin/git-sync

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
    pack /usr/local/bin/gosu

# Sops
RUN cd /tmp                                  && \
    git clone --depth 1 --branch v${SOPS_VERSION} https://github.com/getsops/sops && \
    cd sops                                  && \
    go build -ldflags "-s -w" ./cmd/sops     && \
    strip -g -S -d --strip-debug ./sops      && \
    mv ./sops /usr/local/bin/sops            && \
    chmod +x /usr/local/bin/sops             && \
    sops --version                           && \
    pack /usr/local/bin/sops

# chisel
RUN cd /tmp                                  && \
    git clone --depth 1 --branch v${CHISEL_VERSION} https://github.com/jpillora/chisel && \
    cd chisel                                && \
    go build -ldflags "-s -w" -o chisel .    && \
    strip -g -S -d --strip-debug ./chisel    && \
    mv ./chisel /usr/local/bin/chisel        && \
    chmod +x /usr/local/bin/chisel           && \
    pack /usr/local/bin/chisel

# pangolin
RUN cd /tmp                                  && \
    git clone --depth 1 --branch ${PANGOLIN_VERSION} https://github.com/fosrl/cli && \
    cd cli                                   && \
    go build -ldflags "-s -w" -o pangolin .  && \
    strip -g -S -d --strip-debug ./pangolin  && \
    mv ./pangolin /usr/local/bin/pangolin    && \
    chmod +x /usr/local/bin/pangolin         && \
    pack /usr/local/bin/pangolin

# tini (always compiled from source; musl declares basename() in libgen.h
# only, the glibc string.h declaration that tini relies on is a GNU
# extension, hence the -include flag)
RUN cd /tmp                                  && \
    git clone --depth 1 --branch v${TINI_VERSION} https://github.com/krallin/tini && \
    cd tini                                  && \
    printf '#define TINI_VERSION "%s"\n#define TINI_GIT ""\n' "${TINI_VERSION#v}" \
        > src/tiniConfig.h                   && \
    cc -include libgen.h -o tini src/tini.c  && \
    strip -g -S -d --strip-debug ./tini      && \
    mv ./tini /usr/local/bin/tini            && \
    chmod +x /usr/local/bin/tini             && \
    pack /usr/local/bin/tini

# xray client
RUN arch="${TARGETARCH}${TARGETVARIANT:+/${TARGETVARIANT}}" && \
    case "${arch}" in                           \
        amd64) xrayarch="64" ;;                 \
        arm64) xrayarch="arm64-v8a" ;;          \
        arm/v7) xrayarch="arm32-v7a" ;;         \
        arm/v6) xrayarch="arm32-v6" ;;          \
        386) xrayarch="32" ;;                   \
        ppc64le) xrayarch="ppc64le" ;;          \
        riscv64) xrayarch="riscv64" ;;          \
        s390x) xrayarch="s390x" ;;              \
        *) echo "unsupported TARGETARCH: ${TARGETARCH}"; exit 1 ;; \
    esac                                     && \
    cd /tmp                                  && \
    curl -fL "https://github.com/XTLS/Xray-core/releases/download/v${XRAY_VERSION}/Xray-${TARGETOS}-${xrayarch}.zip" \
        -o xray.zip                          && \
    unzip xray.zip                           && \
    chmod +x xray                            && \
    mv xray /usr/local/bin/xray              && \
    pack /usr/local/bin/xray

# gost
RUN cd /tmp                                  && \
    git clone --depth 1 --branch v${GOST_VERSION} https://github.com/go-gost/gost && \
    cd gost                                  && \
    go build -ldflags "-s -w -X main.version=${GOST_VERSION}" -o gost ./cmd/gost && \
    strip -g -S -d --strip-debug ./gost      && \
    mv ./gost /usr/local/bin/gost            && \
    chmod +x /usr/local/bin/gost             && \
    gost -V                                  && \
    pack /usr/local/bin/gost

FROM alpine:${ALPINE_VERSION} AS rust-binaries

# Trick: export TARGETOS=linux
ARG TARGETOS # linux
# Trick: export TARGETARCH=$(apk --print-arch | sed 's/x86_64/amd64/; s/aarch64/arm64/; s/^x86$/386/; s/^armv6$/arm\/v6/; s/^armv7$/arm\/v7/')
ARG TARGETARCH # amd64 || arm64 || arm/v6 || arm/v7 || 386 || ppc64le || riscv64 || s390x
# Trick: export TARGETVARIANT=$(apk --print-arch | sed 's/armv7/v7/; s/armhf/v6/')
ARG TARGETVARIANT # "" || v6 || v7

RUN apk add --no-cache                          \
        bash                                    \
        build-base                              \
        cargo                                   \
        clang22-dev                             \
        clang22-extra-tools                     \
        clang22-libs                            \
        clang22-static                          \
        cmake                                   \
        git                                     \
        make                                    \
        rust                                    \
        rustup                               && \
    ( if apk add --no-cache upx 2>/dev/null; then \
        printf '%s\n' '#!/bin/sh'               \
            'upx --no-color -4 "$@" || echo "pack: upx failed for $*, keeping the binary as is" >&2' \
            > /usr/local/bin/pack;              \
    else                                        \
        printf '%s\n' '#!/bin/sh'               \
            '# no upx on this platform, keep the binary as is' \
            'exit 0'                            \
            > /usr/local/bin/pack;              \
    fi )                                     && \
    chmod +x /usr/local/bin/pack             && \
    rustup-init -y

ENV PATH=/root/.cargo/bin:$PATH
ENV RUSTFLAGS="-Zlocation-detail=none -Zfmt-debug=none"

RUN rustup toolchain install nightly         && \
    rustup component add rust-src               \
        --toolchain nightly

ARG WSTUNNEL_VERSION=11.1.0

RUN cd /tmp                                  && \
    git clone --depth 1 --branch v${WSTUNNEL_VERSION} https://github.com/erebe/wstunnel && \
    cd wstunnel                              && \
    cargo +nightly build --features=jemalloc    \
        --profile=release --bins             && \
    strip -g -S -d --strip-debug                \
        ./target/release/wstunnel            && \
    mv ./target/release/wstunnel                \
        /usr/local/bin/wstunnel              && \
    chmod +x /usr/local/bin/wstunnel         && \
    wstunnel --help                          && \
    pack /usr/local/bin/wstunnel

FROM alpine:${ALPINE_VERSION}

# Trick: export TARGETOS=linux
ARG TARGETOS # linux
# Trick: export TARGETARCH=$(apk --print-arch | sed 's/x86_64/amd64/; s/aarch64/arm64/; s/^x86$/386/; s/^armv6$/arm\/v6/; s/^armv7$/arm\/v7/')
ARG TARGETARCH # amd64 || arm64 || arm/v6 || arm/v7 || 386 || ppc64le || riscv64 || s390x
# Trick: export TARGETVARIANT=$(apk --print-arch | sed 's/armv7/v7/; s/armhf/v6/')
ARG TARGETVARIANT # "" || v6 || v7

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
        pv                                      \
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
COPY --from=go-binaries /usr/local/bin/gost /usr/local/bin/gost
COPY --from=rust-binaries /usr/local/bin/wstunnel /usr/local/bin/wstunnel

COPY --chown=root:root --chmod=644 ./docker/.bashrc /etc/skel/.bashrc
COPY --link --chown=root:root --chmod=644 ./docker/.bashrc /root/.bashrc
COPY --link --chown=root:root --chmod=644 ./docker/supervisord.conf /etc/supervisor/supervisord.conf
COPY --link --chown=root:root --chmod=755 ./scripts/* /usr/local/bin/
COPY --link --chown=root:root --chmod=644 ./services/* /etc/supervisor/conf.d/

ENV ENTRYPOINTD=/etc/entrypoint.d

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD []
