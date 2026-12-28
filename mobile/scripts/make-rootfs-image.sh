#!/usr/bin/env bash
# Devuan Mobile - cria a imagem ext4 do rootfs (rótulo "devuan-rootfs") para
# microSD ou para a partição userdata (instalação interna).
#
# Uso:
#   mobile/scripts/make-rootfs-image.sh [--size 4G] [--rootfs build/devuan-mobile-cebu-rootfs.tar.gz]
#                                       [--sparse] [--out build/devuan-mobile-cebu-rootfs.img]
#
#   --sparse  gera uma imagem esparsa do Android (img2simg), adequada para
#             `fastboot flash userdata` (o fastboot aceita imagem esparsa e
#             transfere só os blocos usados).
#
# A imagem é criada dentro do container (filesystem Linux) e copiada para build/.
# Pode ser gravada em um microSD com:
#   sudo dd if=build/devuan-mobile-cebu-rootfs.img of=/dev/rdiskN bs=4m
# ou gravada na partição userdata (APAGA OS DADOS DO ANDROID) com:
#   fastboot flash userdata build/devuan-mobile-cebu-rootfs.img
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
IMAGE="${IMAGE:-devuan-mobile-builder:latest}"
SIZE="4G"
ART=""
OUT=""
SPARSE=0

while [ $# -gt 0 ]; do
    case "$1" in
        --size) SIZE="$2"; shift 2 ;;
        --rootfs) ART="$2"; shift 2 ;;
        --sparse) SPARSE=1; shift ;;
        --out) OUT="$2"; shift 2 ;;
        *) echo "Uso: $0 [--size 4G] [--rootfs tar.gz|tar.zst] [--sparse] [--out img]" >&2; exit 2 ;;
    esac
done
if [ -z "$OUT" ]; then
    if [ "$SPARSE" = 1 ]; then OUT="$ROOT/build/devuan-mobile-cebu-rootfs.sparse.img"; else OUT="$ROOT/build/devuan-mobile-cebu-rootfs.img"; fi
fi

if [ -z "$ART" ]; then
    for c in "$ROOT/build/devuan-mobile-cebu-rootfs.tar.zst" "$ROOT/build/devuan-mobile-cebu-rootfs.tar.gz"; do
        [ -f "$c" ] && { ART="$c"; break; }
    done
fi
[ -n "$ART" ] && [ -f "$ART" ] || { echo "ERRO: rootfs tarball não encontrado (rode mobile/build.sh)" >&2; exit 1; }
# docker --mount exige caminhos absolutos
case "$ART" in /*) ;; *) ART="$(cd "$(dirname "$ART")" && pwd)/$(basename "$ART")" ;; esac
case "$OUT" in /*) ;; *) OUT="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")" ;; esac

case "$ART" in
    *.tar.zst|*.tzst) DECOMP="zstd -dc" ;;
    *.tar.gz|*.tgz)  DECOMP="gzip -dc" ;;
    *) echo "ERRO: formato de rootfs não suportado: $ART" >&2; exit 1 ;;
esac

CONTAINER="devuan-mobile-rootfsimg-$$"
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
mkdir -p "$(dirname "$OUT")"

# Firmware proprietário extraído do aparelho (opcional; ver extract-vendor-firmware.sh)
FW_MOUNT=()
if [ -d "$ROOT/build/firmware/vendor" ] && [ -n "$(ls -A "$ROOT/build/firmware/vendor" 2>/dev/null)" ]; then
    FW_MOUNT=(--mount "type=bind,source=$ROOT/build/firmware/vendor,target=/in/vendor-fw,readonly")
    echo "==> Incluindo firmware do aparelho de build/firmware/vendor em /lib/firmware/"
else
    echo "AVISO: build/firmware/vendor ausente/vazio; a imagem sairá SEM o firmware do touch (rode extract-vendor-firmware.sh)."
fi

echo "==> Criando imagem ext4 $SIZE com rótulo devuan-rootfs a partir de $(basename "$ART")"
docker create --name "$CONTAINER" --platform linux/arm64 \
    --mount "type=bind,source=$ART,target=/in/rootfs.tar,readonly" \
    ${FW_MOUNT[@]+"${FW_MOUNT[@]}"} \
    -e DECOMP="$DECOMP" -e SIZE="$SIZE" -e SPARSE="$SPARSE" \
    "$IMAGE" bash -eu -c '
set -e
[ -f /tmp/rootfs.img ] 2>/dev/null && rm -f /tmp/rootfs.img
rm -rf /tmp/rootfs && mkdir -p /tmp/rootfs
echo "  extraindo rootfs..."
$DECOMP /in/rootfs.tar | tar -x -C /tmp/rootfs
R=/tmp/rootfs

# Firmware proprietário do aparelho (FocalTech FT8006S_AA etc.), se disponível
if [ -d /in/vendor-fw ] && [ -n "$(ls -A /in/vendor-fw)" ]; then
    mkdir -p "$R/lib/firmware"
    cp -a /in/vendor-fw/. "$R/lib/firmware/"
    echo "  firmware instalado em /lib/firmware (touch FocalTech etc.)"
fi

# getty extra no console USB (ttyGS0) e no console de vídeo (tty1 já existe)
if ! grep -q "ttyGS0" "$R/etc/inittab"; then
    printf "\n# Devuan Mobile: console USB ACM (gadget serial) e video\nTGS0:2345:respawn:/sbin/getty -L ttyGS0 115200 vt100\n" >> "$R/etc/inittab"
fi

# resolv.conf neutro
printf "nameserver 1.1.1.1\nnameserver 9.9.9.9\n" > "$R/etc/resolv.conf"

truncate -s "$SIZE" /tmp/rootfs.img
mkfs.ext4 -q -F -L devuan-rootfs -m 0 -d /tmp/rootfs /tmp/rootfs.img
# checagem rápida da imagem
e2fsck -fn /tmp/rootfs.img >/dev/null
if [ "$SPARSE" = 1 ]; then
    img2simg /tmp/rootfs.img /tmp/rootfs-out.img
    rm -f /tmp/rootfs.img
    echo "  imagem esparsa criada: $(stat -c %s /tmp/rootfs-out.img) bytes"
else
    mv /tmp/rootfs.img /tmp/rootfs-out.img
    echo "  imagem criada: $(stat -c %s /tmp/rootfs-out.img) bytes"
fi
' >/dev/null

docker start -a "$CONTAINER" >/dev/null
docker cp "$CONTAINER:/tmp/rootfs-out.img" "$OUT"
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true

ls -lh "$OUT"
shasum -a 256 "$OUT" | tee "$OUT.sha256"
