#!/usr/bin/env bash
# Devuan Mobile - constrói o initramfs de bring-up (busybox-static arm64 + init)
# Saída: build/devuan-mobile-cebu-initramfs.cpio.gz
#
# Uso: mobile/scripts/build-initramfs.sh
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
IMAGE="${IMAGE:-devuan-mobile-builder:latest}"
OUT="$ROOT/build/devuan-mobile-cebu-initramfs.cpio.gz"
CONTAINER="devuan-mobile-initramfs-$$"

mkdir -p "$ROOT/build"
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true

# Firmware proprietário (ex.: touch FocalTech) precisa estar disponível já no
# initramfs, pois o driver embutido faz probe antes do switch_root para o rootfs.
FW_MOUNT=()
if [ -d "$ROOT/build/firmware/vendor" ] && [ -n "$(ls -A "$ROOT/build/firmware/vendor" 2>/dev/null)" ]; then
    FW_MOUNT=(--mount "type=bind,source=$ROOT/build/firmware/vendor,target=/src/vendor-fw,readonly")
fi

docker create --name "$CONTAINER" --platform linux/arm64 \
    --mount "type=bind,source=$ROOT/mobile/initramfs/init,target=/src/init,readonly" \
    ${FW_MOUNT[@]+"${FW_MOUNT[@]}"} \
    "$IMAGE" bash -eu -c '
set -e
export DEBIAN_FRONTEND=noninteractive
if [ ! -x /bin/busybox ] && [ ! -x /usr/bin/busybox ]; then
    apt-get update -qq >/dev/null 2>&1
    apt-get install -y --no-install-recommends busybox-static cpio >/dev/null 2>&1
fi
BB=$(command -v busybox)
rm -rf /tmp/initramfs && mkdir -p /tmp/initramfs/bin /tmp/initramfs/sbin /tmp/initramfs/dev \
    /tmp/initramfs/proc /tmp/initramfs/sys /tmp/initramfs/run /tmp/initramfs/tmp \
    /tmp/initramfs/newroot /tmp/initramfs/etc
cp "$BB" /tmp/initramfs/bin/busybox
chmod 755 /tmp/initramfs/bin/busybox
for a in $(/tmp/initramfs/bin/busybox --list); do
    [ "$a" = busybox ] && continue
    ln -sf busybox /tmp/initramfs/bin/"$a"
    ln -sf ../bin/busybox /tmp/initramfs/sbin/"$a"
done
cp /src/init /tmp/initramfs/init
chmod 755 /tmp/initramfs/init
# Só o firmware necessário ANTES do switch_root vai no initramfs (touch e GPU);
# os firmwares grandes de modem/ADSP/CDSP/Venus ficam no rootfs (/lib/firmware)
# para não inflar o ramdisk (o ABL reserva uma região limitada para kernel+ramdisk).
if [ -d /src/vendor-fw ]; then
    for f in qcom/sm6115/Motorola/cebu/focaltech_ts_fw_dsbj.bin \
             qcom/sm6115/Motorola/cebu/a610_zap.mbn \
             FT8006U_Pramboot.bin \
             regulatory.db regulatory.db.p7s; do
        if [ -f "/src/vendor-fw/$f" ]; then
            mkdir -p "/tmp/initramfs/lib/firmware/$(dirname "$f")"
            cp -a "/src/vendor-fw/$f" "/tmp/initramfs/lib/firmware/$f"
        fi
    done
fi
echo "root::0:0:root:/root:/bin/sh" > /tmp/initramfs/etc/passwd
echo "devuan-initramfs" > /tmp/initramfs/etc/hostname
mkdir -p /out
cd /tmp/initramfs
find . -print0 | LC_ALL=C sort -z | cpio --null -o -H newc --owner=0:0 2>/dev/null | gzip -9 -n > /out/initramfs.cpio.gz
' >/dev/null

docker start -a "$CONTAINER" >/dev/null
docker cp "$CONTAINER:/out/initramfs.cpio.gz" "$OUT"
docker rm -f "$CONTAINER" >/dev/null 2>&1 || true

echo "==> Initramfs: $OUT ($(du -h "$OUT" | cut -f1))"
file "$OUT"
