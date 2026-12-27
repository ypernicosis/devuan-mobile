#!/usr/bin/env bash
# Devuan Mobile - entra no rootfs Devuan Mobile no telefone (chroot não destrutivo).
#
# Uso:
#   mobile/scripts/chroot-enter.sh                 # shell interativo (TTY)
#   mobile/scripts/chroot-enter.sh 'comando aqui'  # executa comando e sai
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$HERE/lib-phone.sh"

phone_require_root

if [ "$#" -gt 0 ]; then
    phone_in_chroot "$*"
    exit $?
fi

# Modo interativo: instala um pequeno wrapper no aparelho e usa `adb shell -t`.
WRAPPER="$(mktemp)"
trap 'rm -f "$WRAPPER"' EXIT
{
    echo '#!/system/bin/sh'
    phone_remote_preamble
    cat <<EOF
exec chroot "\$R" /usr/bin/env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/root TERM=\${TERM:-xterm-256color} LANG=C.UTF-8 LC_ALL=C.UTF-8 /bin/bash -i
EOF
} > "$WRAPPER"
phone push "$WRAPPER" "$DEVICE_STAGE/devuan-enter.sh" >/dev/null
trap 'rm -f "$WRAPPER"; phone shell "setenforce 1 2>/dev/null || true" >/dev/null 2>&1 || true' EXIT
phone shell -t "sh '$DEVICE_STAGE/devuan-enter.sh'"
