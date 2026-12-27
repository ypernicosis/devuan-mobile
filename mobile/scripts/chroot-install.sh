#!/usr/bin/env bash
# Devuan Mobile - instala o rootfs Devuan Mobile no telefone em /data/local/tmp/devuan
# (chroot não destrutivo; NÃO grava em boot/system/vendor/userdata além de /data/local/tmp).
#
# Uso: mobile/scripts/chroot-install.sh [caminho-do-tarball.tar.gz|.tar.zst]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
. "$HERE/lib-phone.sh"

ART="${1:-}"
if [ -z "$ART" ]; then
    for cand in "$ROOT/build/devuan-mobile-cebu-rootfs.tar.gz" "$ROOT/build/devuan-mobile-cebu-rootfs.tar.zst"; do
        [ -f "$cand" ] && { ART="$cand"; break; }
    done
fi
[ -n "$ART" ] && [ -f "$ART" ] || {
    echo "ERRO: artefato não encontrado. Rode ./mobile/build.sh e passe o caminho do .tar.gz/.tar.zst." >&2
    exit 1
}

case "$ART" in
    *.tar.gz|*.tgz)  MODE=gz ;;
    *.tar.zst|*.tzst) MODE=zst ;;
    *) echo "ERRO: formato não suportado (use .tar.gz ou .tar.zst): $ART" >&2; exit 1 ;;
esac

phone_require_root
echo "==> Aparelho: $(phone shell 'getprop ro.product.model; getprop ro.build.version.release' 2>/dev/null | tr '\r\n' ' ')"
echo "==> Bateria: $(phone shell 'dumpsys battery | grep -E "level|status" | tr "\n" " "' 2>/dev/null | tr '\r' ' ')"

REMOTE="$DEVICE_STAGE/$(basename "$ART")"
SIZE="$(wc -c < "$ART" | tr -d ' ')"
REMOTE_SIZE="$(phone shell "stat -c %s '$REMOTE' 2>/dev/null || echo 0" | tr -d '\r')"
if [ "$SIZE" != "$REMOTE_SIZE" ]; then
    echo "==> Enviando $(basename "$ART") ($(du -h "$ART" | cut -f1)) para $REMOTE"
    phone push "$ART" "$REMOTE" | tail -2
else
    echo "==> Tarball já está no aparelho ($REMOTE)"
fi

# Encerra processos órfãos de sessões antigas do chroot e desmonta o rootfs antigo
# (proc/sys/dev/run/tmp são tmpfs/bind mounts) antes de apagar.
# (padrões ancorados com ^ para não casarem com a linha de comando deste próprio shell)
KILL_CHROOT="pkill -x udevd 2>/dev/null; pkill -x phoc 2>/dev/null; pkill -x phosh 2>/dev/null; pkill -x phosh-osk-stub 2>/dev/null; pkill -x squeekboard 2>/dev/null; pkill -x dbus-run-session 2>/dev/null; pkill -x dbus-daemon 2>/dev/null; pkill -f '^/usr/libexec/gsd-' 2>/dev/null; pkill -f '^/usr/libexec/phosh' 2>/dev/null; pkill -f '^/bin/sh /usr/local/bin/devuan-mobile-session' 2>/dev/null; sleep 0.5; true"
UNMOUNT="$KILL_CHROOT; for m in dev/shm tmp run dev/pts dev sys proc; do umount -l '$DEVICE_ROOTFS/'\$m 2>/dev/null || true; done; umount -l /dev/shm 2>/dev/null || true"
if [ "$MODE" = gz ]; then
    EXTRACT="$UNMOUNT; rm -rf '$DEVICE_ROOTFS' && mkdir -p '$DEVICE_ROOTFS' && cd '$DEVICE_ROOTFS' && tar -xzf '$REMOTE'"
else
    EXTRACT="command -v /data/data/com.termux/files/usr/bin/tar >/dev/null 2>&1 || { echo 'ERRO: .tar.zst exige o GNU tar do Termux; use o .tar.gz (extração nativa via toybox) ou instale tar/zstd no Termux.' >&2; exit 1; }; $UNMOUNT; rm -rf '$DEVICE_ROOTFS' && mkdir -p '$DEVICE_ROOTFS' && cd '$DEVICE_ROOTFS' && PREFIX=/data/data/com.termux/files/usr LD_LIBRARY_PATH=/data/data/com.termux/files/usr/lib /data/data/com.termux/files/usr/bin/tar --zstd -xf '$REMOTE'"
fi

echo "==> Extraindo rootfs em $DEVICE_ROOTFS (no Android, sem tocar em partições do sistema)"
phone shell "setenforce 0 2>/dev/null || true; $EXTRACT; rc=\$?; setenforce 1 2>/dev/null || true; [ \$rc -eq 0 ] || { echo ERRO_EXTRACAO rc=\$rc >&2; exit \$rc; }; echo EXTRACT_OK; du -sh '$DEVICE_ROOTFS' | cut -f1" | tr -d '\r' | tail -5

echo "==> Teste rápido do chroot (Devuan Mobile)"
"$HERE/chroot-enter.sh" 'cat /etc/devuan-mobile-release | head -4; echo; devuan-mobile-info | head -14'

echo "==> Rootfs instalado. Entre com: $HERE/chroot-enter.sh"
