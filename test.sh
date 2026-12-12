#!/bin/bash
set -eu

PLATFORMS=(
    "linux/amd64"
    "linux/arm64"
    "linux/arm/v6"
    "linux/arm/v7"
    "linux/386"
    # "linux/ppc64le" # does not work with rust
    # "linux/riscv64" # does not work with rust
    # "linux/s390x" # does not work with rust
)

for platform in "${PLATFORMS[@]}"; do
    tag="test:$(printf '%s' "${platform}" | sed -E 's@^(linux|windows)/@@; s@/@_@')"

    echo "==> building ${platform} as ${tag}"
    docker build --platform "${platform}" -t "${tag}" .

    echo "==> testing ${platform}"
    if docker run --rm -i --platform "${platform}" --entrypoint /bin/bash "${tag}" <<'CONTAINER_TESTS'
set -e

check() {
    if out=$("$@" 2>/dev/null); then :; else
        rc=$?
        echo "FAIL (${rc}): $*" >&2
        exit ${rc}
    fi
    printf 'ok: %s\n' "$(printf '%s\n' "${out}" | sed -n '1p')"
}

echo "--- go binaries ---"
check gotemplate --version
check git-sync --version
check gosu --version
check sops --version
check chisel --version
check pangolin --help
check tini --version
check xray version
check gost -V
check wstunnel --help

echo "--- toolbox ---"
check jq --version
check python3 --version
for tool in bash curl file find xargs diff git git-lfs socat tmux tor sockd ip uuidgen whois tree pv zstd xz zip unzip nano less jq openssl; do
    which "${tool}" >/dev/null || { echo "missing: ${tool}" >&2; exit 1; }
done
echo "toolbox commands present"
python3 -c 'import requests, yaml, tqdm, filelock, tomlkit, xmltodict; print("ok: python deps")'

echo "--- all checks passed ---"
CONTAINER_TESTS
    then
        echo "==> ${platform} PASS"
    else
        echo "==> ${platform} FAIL"
        exit 1
    fi
done
