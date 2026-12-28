#!/usr/bin/env bash
# Devuan Mobile - instalação Linux-only no Moto G9 Power (cebu), removendo o Android.
#
# O que faz (com o aparelho no fastboot do ABL, tela "AP Fastboot Flash Mode"):
#   1. confere os backups obrigatórios em build/backup/ (boot_a, boot_b, dtbo_a, dtbo_b);
#   2. zera dtbo_a/dtbo_b (sem overlay Android: o ABL passa a usar o DTB embutido no boot.img);
#   3. grava build/devuan-mobile-cebu-boot.img no boot_b;
#   4. apaga as partições do Android: super, metadata, misc, recovery_a/b, vbmeta*;
#   5. opcionalmente grava a imagem do rootfs Devuan em userdata (--rootfs <img>).
#
# ATENÇÃO: APAGA TODOS OS DADOS DO ANDROID. Requer --yes-wipe-android.
# Uso:
#   mobile/scripts/wipe-android.sh --yes-wipe-android [--rootfs build/devuan-mobile-cebu-rootfs.img]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
FASTBOOT="${FASTBOOT:-fastboot}"
BOOTIMG="${BOOTIMG:-$ROOT/build/devuan-mobile-cebu-boot.img}"
BACKUP_DIR="$ROOT/build/backup"
CONFIRM=0
ROOTFS_IMG=""

while [ $# -gt 0 ]; do
    case "$1" in
        --yes-wipe-android) CONFIRM=1; shift ;;
        --rootfs) ROOTFS_IMG="$2"; shift 2 ;;
        *) echo "Uso: $0 --yes-wipe-android [--rootfs img]" >&2; exit 2 ;;
    esac
done
if [ "$CONFIRM" != 1 ]; then
    echo "ERRO: este script APAGA o Android inteiro (super, metadata, misc, recovery, dtbo, userdata)." >&2
    echo "      Rode com --yes-wipe-android se for isso mesmo." >&2
    exit 2
fi

for f in boot_a-stock.img boot_b-stock.img dtbo_a-stock.img dtbo_b-stock.img; do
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
head -c 4096 /dev/zero > "$ZERO" 2>/dev/null || dd if=/dev/zero of="$ZERO" bs=4096 count=1 2>/dev/null

step() { echo; echo "==> $*"; }

step "1/6 Zerando dtbo_a e dtbo_b (remove o overlay Android; ABL usará o DTB do boot.img)"
fb flash dtbo_a "$ZERO" 2>&1 | tail -2
fb flash dtbo_b "$ZERO" 2>&1 | tail -2

step "2/6 Gravando o boot.img mainline (v2, DTB embutido, sem dtbo) em boot_b"
fb flash boot_b "$BOOTIMG" 2>&1 | tail -2

step "3/6 Apagando o Android: super (system/vendor/product), metadata, misc, recovery, vbmeta"
for p in super metadata misc recovery_a recovery_b vbmeta_a vbmeta_b vbmeta_system_a vbmeta_system_b; do
    if out="$(fb erase "$p" 2>&1)"; then
        echo "    $p: apagado"
    else
        echo "    $p: não apagado pelo fastboot ($(echo "$out" | tail -1 | tr -d '\r')) — será limpo depois no Linux"
    fi
done

if [ -n "$ROOTFS_IMG" ]; then
    [ -f "$ROOTFS_IMG" ] || { echo "ERRO: imagem de rootfs não encontrada: $ROOTFS_IMG" >&2; exit 1; }
    step "4/6 Gravando o rootfs Devuan em userdata: $(basename "$ROOTFS_IMG")"
    fb flash userdata "$ROOTFS_IMG" 2>&1 | tail -3
else
    step "4/6 userdata: não foi gravado rootfs agora (use --rootfs ou grave depois)"
fi

step "5/6 Marcando o slot b como ativo"
fb --set-active=b 2>&1 | tail -2 || true

step "6/6 Concluído"
echo "    boot_b = boot.img mainline; dtbo_a/dtbo_b zerados; Android apagado."
echo "    Para reiniciar: fastboot reboot"
echo "    Para voltar ao Android (se precisar): restaure boot_b-stock.img, dtbo_b-stock.img,"
echo "    boot_a-stock.img, dtbo_a-stock.img e regrave o super/metadata/userdata originais."
