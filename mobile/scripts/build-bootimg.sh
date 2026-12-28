#!/usr/bin/env bash
# Devuan Mobile - gera o boot.img (cabeçalho Android v2) para o Moto G9 Power (cebu)
# a partir do kernel mainline, DTB DSBJ e initramfs de bring-up.
#
# Saída: build/devuan-mobile-cebu-boot.img
# Uso: mobile/scripts/build-bootimg.sh
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
K="$ROOT/build/kernel"
OUT="$ROOT/build/devuan-mobile-cebu-boot.img"
INITRAMFS="$ROOT/build/devuan-mobile-cebu-initramfs.cpio.gz"
DTB="$K/sm6115-motorola-cebu-dsbj.dtb"

# O bootloader do Moto G9 Power usa kernel arm64 SEM compressão no boot.img
# (o boot_b stock tem "ARMd" em 0x38, 31,7 MB, não gzip). Por isso empacotamos
# build/kernel/Image (não Image.gz).
KERNEL="$K/Image"
[ -f "$KERNEL" ] || KERNEL="$K/Image.gz"
[ -f "$KERNEL" ] || { echo "ERRO: $K/Image ausente; rode mobile/scripts/build-kernel.sh" >&2; exit 1; }
[ -f "$DTB" ] || { echo "ERRO: $DTB ausente; rode mobile/scripts/build-kernel.sh" >&2; exit 1; }
[ -f "$INITRAMFS" ] || "$HERE/build-initramfs.sh"

# Cmdline de bring-up: console de vídeo (fbcon no painel FT8006S) + serial Qualcomm
# (earlycon) e initramfs com shell USB ACM + rede ECM. O rootfs é localizado pelo
# rótulo "devuan-rootfs" (microSD ou partição interna) pelo /init do initramfs.
CMDLINE="console=ttyMSM0,115200n8 earlycon=msm_geni_serial,0x4a90000 console=tty0 loglevel=7 rootwait rw audit=0"

python3 "$HERE/mkbootimg-v2.py" \
    --kernel "$KERNEL" \
    --ramdisk "$INITRAMFS" \
    --dtb "$DTB" \
    --cmdline "$CMDLINE" \
    --name "Devuan Mobile cebu" \
    --pagesize 4096 \
    --base 0x00000000 \
    --kernel_offset 0x00008000 \
    --ramdisk_offset 0x01000000 \
    --second_offset 0x00000000 \
    --tags_offset 0x00000100 \
    --dtb_offset 0x01f00000 \
    --os_version 16.0.0 --os_patch_level 2026-01 \
    -o "$OUT"

echo "==> Conferindo cabeçalho gerado:"
python3 "$HERE/bootimg-info.py" "$OUT"
echo "==> SHA-256:"
shasum -a 256 "$OUT" | tee "$OUT.sha256"
