#!/usr/bin/env bash
# Devuan Mobile - build reproduzível (Docker arm64) do rootfs para motorola-cebu
#
# Uso:
#   ./mobile/build.sh            # constrói imagem builder + rootfs (.tar.zst e .tar.gz)
#   ./mobile/build.sh docker     # só a imagem builder
#   ./mobile/build.sh rootfs     # só o rootfs (reaproveita a imagem builder e o volume)
#   SKIP_GZ=1 ./mobile/build.sh rootfs   # só .tar.zst (mais rápido)
#
# Como funciona:
#   - O rootfs é construído em um volume Docker (filesystem Linux de verdade), pois o
#     debootstrap/dpkg não funciona em bind mount do macOS (virtiofs).
#   - O repositório é montado somente-leitura em /repo (scripts, overlay, listas).
#   - Ao final os artefatos são copiados para ./build/ via `docker cp` e o manifesto
#     de pacotes é atualizado em mobile/packages/rootfs.manifest.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMAGE="${IMAGE:-devuan-mobile-builder:latest}"
VOLUME="${VOLUME:-devuan-mobile-build}"
CONTAINER="devuan-mobile-build-$$"
CMD="${1:-all}"

build_docker() {
    echo "==> Construindo imagem builder arm64 ($IMAGE)"
    docker build --platform linux/arm64 -f "$ROOT/mobile/docker/builder.Dockerfile" -t "$IMAGE" "$ROOT"
}

build_rootfs() {
    echo "==> Construindo rootfs Devuan Mobile (cebu) dentro do container arm64"
    docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
    local rc=0
    docker run --name "$CONTAINER" --privileged \
        -e SKIP_GZ="${SKIP_GZ:-0}" \
        -e ROOT=/repo -e BUILD=/build \
        -v "$VOLUME:/build" \
        -v "$ROOT:/repo:ro" \
        "$IMAGE" bash /repo/mobile/scripts/build-rootfs.sh || rc=$?
    if [ "$rc" -ne 0 ]; then
        echo "ERRO: build do rootfs falhou (código $rc)" >&2
        docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
        return "$rc"
    fi
    echo "==> Copiando artefatos para $ROOT/build"
    mkdir -p "$ROOT/build"
    local files=(devuan-mobile-cebu-rootfs.tar.zst)
    if [ "${SKIP_GZ:-0}" != "1" ]; then
        files+=(devuan-mobile-cebu-rootfs.tar.gz)
    else
        rm -f "$ROOT/build/devuan-mobile-cebu-rootfs.tar.gz"
    fi
    files+=(SHA256SUMS devuan-mobile-cebu-packages.txt devuan-mobile-cebu-checks.txt)
    for f in "${files[@]}"; do
        docker cp "$CONTAINER:/build/$f" "$ROOT/build/$f"
    done
    docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
    cp "$ROOT/build/devuan-mobile-cebu-packages.txt" "$ROOT/mobile/packages/rootfs.manifest"
    echo "==> Pronto:"
    ls -lh "$ROOT/build/devuan-mobile-cebu-rootfs.tar."* "$ROOT/build/SHA256SUMS"
}

case "$CMD" in
    all)    build_docker; build_rootfs ;;
    docker) build_docker ;;
    rootfs) build_rootfs ;;
    *) echo "Uso: $0 [all|docker|rootfs]" >&2; exit 2 ;;
esac
