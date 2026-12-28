#!/usr/bin/env bash
# Devuan Mobile - gera o boot.img do Moto G9 Power (cebu) para boot direto pelo ABL.
#
# IMPORTANTE (descoberto e validado no aparelho em 28/12/2026):
#   O ABL da Motorola do cebu NÃO aceita boot.img v2 com DTB na seção dtb quando
#   as partições dtbo estão apagadas (nem a imagem stock v2 sobe assim). O caminho
#   que funciona de forma limpa, sem Android e sem U-Boot, é o formato legado v1:
#     - kernel = gzip(Image mainline) + DTB mainline anexado (Image.gz-dtb)
#     - header_version 1, base 0x10000000, kernel_offset 0x8000,
#       ramdisk_offset 0x01000000, second_offset 0x00f00000, tags_offset 0x100,
#       os_version 0.0.0, os_patch_level 2028-09-21
#   O ABL então usa o caminho "single appended DTB" e ignora o dtbo (apagado).
#   Não troque para v2 sem testar: v2 + dtbo apagado quebra o boot neste aparelho.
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
KERNEL="$K/Image"
PAYLOAD="$ROOT/build/devuan-mobile-cebu-kernel-image.gz-dtb"

[ -f "$KERNEL" ] || { echo "ERRO: $KERNEL ausente; rode mobile/scripts/build-kernel.sh" >&2; exit 1; }
[ -f "$DTB" ] || { echo "ERRO: $DTB ausente; rode mobile/scripts/build-kernel.sh" >&2; exit 1; }
[ -f "$INITRAMFS" ] || "$HERE/build-initramfs.sh"

# Monta o payload gzip(Image) + DTB. O decompressor do ABL devolve o offset do
# DTB anexado logo após o stream gzip; o fallback de DTB único exige que não
# haja um segundo FDT imediatamente depois (o padding de página do boot.img
# garante zeros após o payload).
python3 - "$KERNEL" "$DTB" "$PAYLOAD" <<'PY'
import gzip, sys
img, dtb, out = sys.argv[1:4]
with open(img, "rb") as f:
    data = f.read()
with open(dtb, "rb") as f:
    dt = f.read()
with open(out, "wb") as f:
    f.write(gzip.compress(data, compresslevel=9, mtime=0))
    f.write(dt)
print(f"payload gzip(Image)+DTB: {out} ({len(data)} bytes de Image + {len(dt)} de DTB)")
PY

# Cmdline: o ABL substitui os console= por console=null e acrescenta quiet e
# androidboot.*; o rootfs é localizado pelo rótulo "devuan-rootfs" no initramfs.
CMDLINE="console=ttyMSM0,115200n8 earlycon=msm_geni_serial,0x4a90000 console=tty0 loglevel=7 rootwait rw audit=0"

python3 "$HERE/mkbootimg-v2.py" \
    --header_version 1 \
    --kernel "$PAYLOAD" \
    --ramdisk "$INITRAMFS" \
    --cmdline "$CMDLINE" \
    --pagesize 4096 \
    --base 0x10000000 \
    --kernel_offset 0x00008000 \
    --ramdisk_offset 0x01000000 \
    --second_offset 0x00f00000 \
    --tags_offset 0x00000100 \
    --os_version 0.0.0 --os_patch_level 2028-09-21 \
    -o "$OUT"

echo "==> Conferindo cabeçalho gerado:"
python3 "$HERE/bootimg-info.py" "$OUT"
echo "==> SHA-256:"
shasum -a 256 "$OUT" | tee "$OUT.sha256"
