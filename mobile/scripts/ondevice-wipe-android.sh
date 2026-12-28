#!/usr/bin/env bash
# Devuan Mobile - remove o Android do Moto G9 Power (cebu) rodando DENTRO do
# Linux já iniciado pelo ABL (Devuan ou initramfs com console USB).
#
# Por que não é pelo fastboot do ABL: o fastboot da Motorola recusa apagar
# várias partições ("Permission denied" em misc/userdata/dtbo_b etc.) e recusa
# gravar recovery_b ("Preflash validation failed"). Rodando como root no Linux
# não há essas restrições: usamos blkdiscard no eMMC (libera/descarta os blocos;
# leituras passam a retornar zeros).
#
# O que é apagado:
#   boot_a, dtbo_a, dtbo_b, recovery_a, recovery_b, metadata, misc, super
#   e a cauda da userdata além do rootfs Devuan (4 GiB por padrão).
# O que NÃO é tocado:
#   boot_b (kernel Linux), userdata (rootfs nos primeiros 4 GiB), partições de
#   firmware/calibração (modem, dsp, bluetooth, persist, fsg, modemst*, devinfo,
#   xbl*, abl*, tz*, hyp*, etc.) e o slot ativo no GPT.
#
# Uso (no aparelho, como root):
#   ./ondevice-wipe-android.sh [--rootfs-gib 4] [--vbmeta-linux /caminho/vbmeta.img]
#
# --vbmeta-linux: grava uma imagem vbmeta mínima válida (64 KiB, gerada com
#   `avbtool make_vbmeta_image --flags 3 --padding_size 65536`) em vbmeta_a,
#   vbmeta_b, vbmeta_system_a e vbmeta_system_b. NÃO deixe vbmeta_b zerada:
#   o ABL retorna INVALID_METADATA e recusa o boot mesmo desbloqueado.
set -euo pipefail

ROOTFS_GIB=4
VBMETA_LINUX=""
while [ $# -gt 0 ]; do
    case "$1" in
        --rootfs-gib) ROOTFS_GIB="$2"; shift 2 ;;
        --vbmeta-linux) VBMETA_LINUX="$2"; shift 2 ;;
        *) echo "Uso: $0 [--rootfs-gib 4] [--vbmeta-linux vbmeta.img]" >&2; exit 2 ;;
    esac
done

[ "$(id -u)" = 0 ] || { echo "ERRO: rode como root no aparelho." >&2; exit 1; }
DEV="${DEV:-/dev/mmcblk0}"

part() {
    local name="$1"
    if [ -e "/dev/disk/by-partlabel/$name" ]; then
        readlink -f "/dev/disk/by-partlabel/$name"
    else
        for f in /sys/class/block/mmcblk0p*/uevent; do
            if grep -q "^PARTNAME=$name$" "$f"; then
                echo "/dev/$(grep '^DEVNAME=' "$f" | cut -d= -f2)"
                return 0
            fi
        done
        return 1
    fi
}

echo "==> Apagando partições do Android via blkdiscard"
for p in boot_a dtbo_a dtbo_b recovery_a recovery_b metadata misc super; do
    d="$(part "$p")" || { echo "AVISO: partição $p não encontrada"; continue; }
    if blkdiscard -f "$d" 2>/dev/null; then
        echo "    $p ($d): descartada"
    else
        echo "    $p ($d): blkdiscard falhou; gravando zeros nos primeiros 64 MiB"
        dd if=/dev/zero of="$d" bs=1M count=64 conv=fsync status=none
    fi
done

echo "==> Cauda da userdata além de ${ROOTFS_GIB} GiB (dados antigos do Android)"
ud="$(part userdata)"
sz="$(blockdev --getsize64 "$ud")"
off="$((ROOTFS_GIB * 1024 * 1024 * 1024))"
if [ "$sz" -gt "$off" ]; then
    len="$((sz - off))"
    if blkdiscard -f -o "$off" -l "$len" "$ud" 2>/dev/null; then
        echo "    userdata: offset=$off len=$len descartada"
    else
        echo "    AVISO: blkdiscard da cauda falhou (rootfs nos primeiros ${ROOTFS_GIB} GiB intacto)"
    fi
fi

if [ -n "$VBMETA_LINUX" ]; then
    [ -f "$VBMETA_LINUX" ] || { echo "ERRO: $VBMETA_LINUX não existe" >&2; exit 1; }
    echo "==> Gravando vbmeta Linux mínima (64 KiB) em vbmeta_a, vbmeta_b, vbmeta_system_a, vbmeta_system_b"
    for p in vbmeta_a vbmeta_b vbmeta_system_a vbmeta_system_b; do
        d="$(part "$p")" && dd if="$VBMETA_LINUX" of="$d" bs=64K conv=fsync status=none && echo "    $p: ok"
    done
fi

echo "==> Pronto. O slot b precisa estar marcado como successful no GPT:"
echo "    rode também: python3 mark-boot-successful.py"
