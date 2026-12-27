#!/usr/bin/env bash
# Devuan Mobile - remove o protótipo chroot do aparelho (SOMENTE /data/local/tmp).
# Não toca em partições do Android nem em backups (ex.: boot_b-stock.img).
#
# Uso: mobile/scripts/chroot-remove.sh
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/lib-phone.sh"

phone_require_root
echo "==> Removendo o protótipo Devuan Mobile em $DEVICE_ROOTFS (desmontando antes)"
phone shell "
pkill -x udevd 2>/dev/null; pkill -x phoc 2>/dev/null; pkill -x phosh 2>/dev/null; pkill -x phosh-osk-stub 2>/dev/null; pkill -x squeekboard 2>/dev/null; pkill -x dbus-run-session 2>/dev/null; pkill -x dbus-daemon 2>/dev/null; pkill -f '^/usr/libexec/gsd-' 2>/dev/null; pkill -f '^/usr/libexec/phosh' 2>/dev/null; pkill -f '^/bin/sh /usr/local/bin/devuan-mobile-session' 2>/dev/null; sleep 0.5
for m in dev/shm tmp run dev/pts dev sys proc; do umount -l '$DEVICE_ROOTFS/'\$m 2>/dev/null || true; done
umount -l /dev/shm 2>/dev/null || true
rm -rf '$DEVICE_ROOTFS' '$DEVICE_STAGE'/devuan-mobile-cebu-rootfs.tar.* '$DEVICE_STAGE'/devuan-rootfs.tar.zst '$DEVICE_STAGE'/devuan-enter.sh
setenforce 1 2>/dev/null || true
echo REMOVED_OK
ls -la '$DEVICE_STAGE' | grep -i devuan || true
" | tr -d '\r'
echo "==> Protótipo removido. O Android não foi alterado."
