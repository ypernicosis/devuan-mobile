#!/usr/bin/env bash
# Devuan Mobile - compila o kernel mainline (valpackett/linux-qclaptops, branch uwu-next)
# com os patches do perfil motorola-cebu (painel DSBJ FT8006S + DTS) e o fragmento de
# configuração boards/kernel-configs/cebu.fragment.
#
# Roda em container Linux arm64 nativo (Docker) usando o volume devuan-mobile-kernel
# (o kernel precisa de filesystem Linux; bind mounts do macOS não servem para compilar).
#
# Uso: mobile/scripts/build-kernel.sh [--clean]
# Saídas: build/kernel/{Image.gz,sm6115-motorola-cebu-dsbj.dtb,.config,System.map}
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
IMAGE="${IMAGE:-devuan-mobile-builder:latest}"
VOLUME="${VOLUME:-devuan-mobile-kernel}"
KERNEL_URL="${KERNEL_URL:-https://github.com/valpackett/linux-qclaptops.git}"
KERNEL_BRANCH="${KERNEL_BRANCH:-uwu-next}"
KERNEL_BASE="${KERNEL_BASE:-b97bcfe6f197f8b796f26c2c7fffd94893807fe0}"
JOBS="${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}"
CONTAINER="devuan-mobile-kernel-build-$$"
CLEAN="${1:-}"

[ -d "$ROOT/kernel/cebu-dsbj" ] || { echo "ERRO: diretório kernel/cebu-dsbj ausente" >&2; exit 1; }
ls "$ROOT"/kernel/cebu-dsbj/*.patch >/dev/null 2>&1 || { echo "ERRO: nenhum patch em kernel/cebu-dsbj" >&2; exit 1; }

docker volume create "$VOLUME" >/dev/null
mkdir -p "$ROOT/build/kernel"
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true

docker create --name "$CONTAINER" --platform linux/arm64 \
    --mount "type=bind,source=$ROOT/kernel/cebu-dsbj,target=/patches,readonly" \
    --mount "type=bind,source=$ROOT/boards/kernel-configs,target=/cfg,readonly" \
    --mount "type=bind,source=$ROOT/build/kernel,target=/out" \
    -v "$VOLUME:/k" \
    -e KERNEL_URL="$KERNEL_URL" -e KERNEL_BRANCH="$KERNEL_BRANCH" -e KERNEL_BASE="$KERNEL_BASE" \
    -e JOBS="$JOBS" -e CLEAN="$CLEAN" \
    "$IMAGE" bash -eu -c '
K=/k/linux
cd /k
if [ ! -d "$K/.git" ]; then
    echo "==> Clonando kernel $KERNEL_URL ($KERNEL_BRANCH)"
    rm -rf "$K"
    git clone -q --depth 80 -b "$KERNEL_BRANCH" "$KERNEL_URL" "$K"
else
    echo "==> Reaproveitando clone em $K (buscando atualizações)"
    git -C "$K" fetch -q --depth 80 origin "$KERNEL_BRANCH" || true
fi
cd "$K"
if [ "$CLEAN" = "--clean" ]; then
    echo "==> Limpeza completa (--clean)"
    git clean -qfdx
fi
git config user.name "Devuan Mobile Builder"
git config user.email "builder@devuan-mobile.invalid"
if ! git cat-file -e "$KERNEL_BASE^{commit}" 2>/dev/null; then
    echo "ERRO: commit base $KERNEL_BASE não encontrado no clone" >&2; exit 1
fi
git checkout -q -B cebu-dsbj "$KERNEL_BASE"
git reset -q --hard "$KERNEL_BASE"
echo "==> Aplicando patches de kernel/cebu-dsbj"
git am -q /patches/*.patch
git --no-pager log --oneline -4

export ARCH=arm64
make -s defconfig
scripts/kconfig/merge_config.sh -m -O "$K" .config /cfg/cebu.fragment >/dev/null
make -s olddefconfig
grep -q "^CONFIG_DRM_MSM=y" .config || { echo "ERRO: CONFIG_DRM_MSM não ficou =y" >&2; exit 1; }
grep -q "^CONFIG_DRM_PANEL_FOCALTECH_FT8006S=y" .config || { echo "ERRO: painel não ficou =y" >&2; exit 1; }

echo "==> Compilando Image.gz + sm6115-motorola-cebu-dsbj.dtb (-j$JOBS)"
make -j"$JOBS" Image.gz qcom/sm6115-motorola-cebu-dsbj.dtb

cp arch/arm64/boot/Image /out/Image
cp arch/arm64/boot/Image.gz /out/Image.gz
cp arch/arm64/boot/dts/qcom/sm6115-motorola-cebu-dsbj.dtb /out/
cp .config /out/kernel.config
cp System.map /out/System.map
echo "==> Concluído"
ls -l /out/Image /out/Image.gz /out/sm6115-motorola-cebu-dsbj.dtb
' >/dev/null

docker start -a "$CONTAINER"
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true

echo "==> Kernel: $ROOT/build/kernel/Image.gz ($(du -h "$ROOT/build/kernel/Image.gz" | cut -f1))"
echo "==> DTB:    $ROOT/build/kernel/sm6115-motorola-cebu-dsbj.dtb"
