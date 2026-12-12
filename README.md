# netman — Network Services for Embedded and IoT

**netman** is an Alpine-based container image with a toolbox of network services on
board — proxies, tunnels, and configuration sync — supervised and ready for embedded
and IoT boards. One multi-arch image covers everything from a Raspberry Pi Zero to
RISC-V SBCs.

![Last Commit](https://img.shields.io/github/last-commit/circumspectlabs/netman)
![License](https://img.shields.io/github/license/circumspectlabs/netman)

## Overview

The container runs [supervisor](http://supervisord.org/) as its main process. You can
manage multiple services right in the container. `./services` is full of examples
what and how you can configure it.

- **Alpine runtime** with a full interactive toolbox on the side.
- **Static Go binaries** built from pinned sources (`CGO_ENABLED=0`), stripped and
  UPX-packed where the platform supports it.
- **Diverse set of architectures** from one multi-arch manifest — no per-board builds.
- **Entrypoint hooks** — executables in `/etc/entrypoint.d` run at startup, before
  any service.

## Image

Published as `ghcr.io/circumspectlabs/netman`; `docker pull` resolves the right
architecture automatically.

| Architecture | Platform | Typical boards | On-disk size | On-pull size |
|---|---|---|---|---|
| x86-64 | `linux/amd64` | desktops, servers, mini-PCs, some NASes | ~450 MB | ~155 MB |
| ARM64 | `linux/arm64` | Raspberry Pi 4/5, most modern SBCs, macboobs | ~440 MB | ~140 MB |
| ARM32v6 | `linux/arm/v6` | Raspberry Pi 1/Zero | ~425 MB | ~140 MB |
| ARM32v7 | `linux/arm/v7` | Raspberry Pi 2/3, many IoT SoCs | ~400 MB | ~140 MB |
| x86 | `linux/386` | ancient 32bit PCs | ~435 MB | ~150 MB |
<!-- | PowerPC64 LE | `linux/ppc64le` | POWER servers | ~450 MB | ~140 MB | -->
<!-- | RISC-V 64 | `linux/riscv64` | RISC-V SBCs | ~525 MB | ~140 MB | -->
<!-- | IBM Z | `linux/s390x` | z/Architecture | ~580 MB | ~145 MB | -->

Sizes are from local test builds of the current `master` and may drift slightly
between releases.

## Usage

```bash
# long-running node: supervisor boots, all services stay disabled
docker run -d --name netman ghcr.io/circumspectlabs/netman:latest

# interactive shell on the running node
docker exec -it netman bash

# one-shot shell without supervisor at all (the entrypoint passes
# `sh`/`bash` straight through; any other argument just starts supervisor)
docker run -it --rm ghcr.io/circumspectlabs/netman:latest bash

# run a shipped utility directly, bypassing the entrypoint
docker run --rm --entrypoint gost ghcr.io/circumspectlabs/netman:latest -V

# a node with your own service set: mount the supervisor drop-ins
# and everything they need, then enable what this board should run
docker run -d --name netman \
    -v $(pwd)/supervisor.d:/etc/supervisor/conf.d:ro \
    -v $(pwd)/configs:/etc/configs:ro \
  ghcr.io/circumspectlabs/netman:latest

docker exec -it netman supervisorctl start my-tunnel
```

## Configuration

The service drop-ins in [`services/`](services/) are examples, and the utilities
ship without any ready configuration. The image carries everything necessary to
run them — binaries, runtime dependencies, supervisor integration — while the
configuration itself stays yours. Pick whichever way fits the board:

- **Rebuild the image** with your own set of drop-ins and config files
- **Mount a volume** with your own `*.conf` drop-ins into `/etc/supervisor/conf.d/`
- **Render configuration at start** from initialization scripts in
  `/etc/entrypoint.d/` — e.g. pull the settings with `git-sync`, decrypt with
  `sops`, render with `gotemplate`

## Utilities

| Utility | What it does | Docs |
|---|---|---|
| `chisel` | TCP/UDP tunnels over HTTP(S) between the board and a chisel server, with SSH encryption and authentication | [github.com/jpillora/chisel](https://github.com/jpillora/chisel) |
| `wstunnel` | TCP/UDP tunnels over HTTP(S) between the board and a wstunnel server, lightweight | [github.com/erebe/wstunnel](https://github.com/erebe/wstunnel) |
| `git-sync` | one-way periodic sync of a git repository into a local directory | [github.com/kubernetes/git-sync](https://github.com/kubernetes/git-sync) |
| `gosu` | run a command as another user, from scripts and hooks | [github.com/tianon/gosu](https://github.com/tianon/gosu) |
| `gotemplate` | render text and config files from templates with a YAML/JSON context | [github.com/coveooss/gotemplate](https://github.com/coveooss/gotemplate) |
| `gost` | multi-protocol tunnels, relays and port forwarding | [gost.run](https://gost.run/) |
| `pangolin` | WireGuard tunnel connecting the board to a Pangolin server as a site | [docs.fossorial.io](https://docs.fossorial.io/) |
| `sockd` | Dante SOCKS proxy server, username or unauthenticated access | [inet.no/dante](https://www.inet.no/dante/) |
| `sops` | encrypted secrets in YAML/JSON/env files | [github.com/getsops/sops](https://github.com/getsops/sops) |
| `tini` | tiny init: signal forwarding and zombie reaping | [github.com/krallin/tini](https://github.com/krallin/tini) |
| `xray` | Xray proxy client: VLESS/Reality, Trojan, Shadowsocks and other transports | [xtls.github.io](https://xtls.github.io/en/config/) |

Beyond the table, the image carries plenty of other everyday utilities for
bash scripting on the board.

## Service Management

```sh
supervisorctl status          # what runs and what does not
supervisorctl start my-tunnel # also: stop, restart
supervisorctl tail -f my-tunnel
```

## Entrypoint Hooks

Every executable in the hooks directory runs in lexicographic order at container
start, before supervisor; a failed hook aborts the start. The directory is set by
the `ENTRYPOINTD` environment variable (default `/etc/entrypoint.d`) — the only
environment variable the image defines for now.

## References

- supervisor: http://supervisord.org/
- Alpine packages: https://pkgs.alpinelinux.org/
- GHCR package: https://github.com/circumspectlabs/netman/pkgs/container/netman
