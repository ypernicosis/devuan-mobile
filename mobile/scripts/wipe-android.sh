#!/usr/bin/env bash
# Devuan Mobile - instalação Linux-only no Moto G9 Power (cebu): parte 1 (fastboot do ABL).
#
# ATENÇÃO: APAGA TODOS OS DADOS DO ANDROID. Requer --yes-wipe-android.
#
# O que este script faz (com o aparelho no fastboot do ABL):
#   1. confere os backups obrigatórios em build/backup/ (boot_a, boot_b, dtbo_a, dtbo_b);
#   2. zera dtbo_a/dtbo_b e grava build/devuan-mobile-cebu-boot.img (v1, Image.gz+DTB)
#      em boot_b — o ABL do cebu só inicia Linux direto com esse formato legado v1;
#   3. reativa o slot B (--set-active=b) e reinicia no Linux (initramfs).
#
# O fastboot da Motorola RECUSA apagar super/metadata/misc/recovery/userdata
# ("Permission denied") e gravar recovery_b ("Preflash validation failed").
# Por isso a remoção definitiva do Android é feita DENTRO do Linux já iniciado
# (initramfs/Devuan), com os scripts:
#     mobile/scripts/ondevice-wipe-android.sh   (blkdiscard das partições Android)
#     mobile/scripts/mark-boot-successful.py    (marca boot_b successful no GPT)
# e o rootfs Devuan é gravado em userdata via rede USB (ECM) ou fastboot quando aceito.
# Veja docs/INSTALL.md e docs/ABL.md.
#
# Uso:
#   mobile/scripts/wipe-android.sh --yes-wipe-android
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
FASTBOOT="${FASTBOOT:-fastboot}"
BOOTIMG="${BOOTIMG:-$ROOT/build/devuan-mobile-cebu-boot.img}"
BACKUP_DIR="$ROOT/build/backup"
CONFIRM=0

while [ $# -gt 0 ]; do
    case "$1" in
        --yes-wipe-android) CONFIRM=1; shift ;;
        *) echo "Uso: $0 --yes-wipe-android" >&2; exit 2 ;;
    esac
done
if [ "$CONFIRM" != 1 ]; then
    echo "ERRO: este script APAGA o Android inteiro (super, metadata, misc, recovery, dtbo, userdata)." >&2
    echo "      Rode com --yes-wipe-android se for isso mesmo." >&2
    exit 2
fi

for f in boot_b-stock.img dtbo_a-stock.img dtbo_b-stock.img; do
    [ -f "$BACKUP_DIR/$f" ] || { echo "ERRO: backup ausente: $BACKUP_DIR/$f" >&2; exit 1; }
done
[ -f "$BOOTIMG" ] || { echo "ERRO: $BOOTIMG ausente (rode mobile/scripts/build-bootimg.sh)" >&2; exit 1; }

fb() { "$FASTBOOT" "$@"; }
if ! fb devices 2>/dev/null | grep -qw fastboot; then
    echo "ERRO: aparelho não está no fastboot. Segure Power + Volume Baixo até a tela do fastboot." >&2
    exit 1
fi
echo "==> Aparelho no fastboot:"
fb devices | sed 's/^/    /'

ZERO="$ROOT/build/backup/zero-4k.bin"
[ -f "$ZERO" ] || head -c 4096 /dev/zero > "$ZERO" 2>/dev/null || dd if=/dev/zero of="$ZERO" bs=4096 count=1 2>/dev/null

step() { echo; echo "==> $*"; }

step "1/4 Zerando dtbo_a e dtbo_b (remove o overlay Android; ABL usa o DTB do kernel)"
fb flash dtbo_a "$ZERO" 2>&1 | tail -2
fb flash dtbo_b "$ZERO" 2>&1 | tail -2

step "2/4 Gravando o boot.img Linux-only (v1, gzip(Image)+DTB anexado) em boot_b"
fb flash boot_b "$BOOTIMG" 2>&1 | tail -2

step "3/4 Reativando o slot B (zera retry/unbootable e volta ao boot normal)"
fb --set-active=b 2>&1 | tail -2

echo
echo "==> Fastboot concluído. O aparelho vai reiniciar no Linux (initramfs/Devuan)."
echo "    Próximos passos DENTRO do Linux (como root, veja docs/INSTALL.md):"
echo "      1. gravar o rootfs Devuan em userdata (imagem ext4 label devuan-rootfs);"
echo "      2. mobile/scripts/ondevice-wipe-android.sh --vbmeta-linux vbmeta-linux-64k.img;"
echo "      3. python3 mobile/scripts/mark-boot-successful.py;"
echo "      4. reboot."
