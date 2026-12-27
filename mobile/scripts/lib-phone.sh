#!/usr/bin/env bash
# Devuan Mobile - funções comuns dos scripts de chroot via adb (protótipo não destrutivo).
#
# Nada aqui grava/alterar partições do Android: o rootfs fica em /data/local/tmp/devuan.
# Requisitos: adb, aparelho com depuração USB autorizada e `adb root` funcional
# (LineageOS userdebug). O SELinux é colocado em permissive apenas durante os comandos.

ADB_BIN="${ADB:-adb}"
if [ -n "${ANDROID_SERIAL:-}" ]; then
    ADB_CMD=("$ADB_BIN" -s "$ANDROID_SERIAL")
else
    ADB_CMD=("$ADB_BIN")
fi
DEVICE_ROOTFS="${DEVICE_ROOTFS:-/data/local/tmp/devuan}"
DEVICE_STAGE="${DEVICE_STAGE:-/data/local/tmp}"

phone() { "${ADB_CMD[@]}" "$@"; }

phone_require_device() {
    phone get-state >/dev/null 2>&1 || {
        echo "ERRO: nenhum aparelho adb autorizado. Conecte o Moto G9 Power e autorize a depuração USB." >&2
        exit 1
    }
}

phone_require_root() {
    phone_require_device
    if ! phone shell 'id -u' 2>/dev/null | tr -d '\r' | grep -qx 0; then
        phone root >/dev/null 2>&1 || true
        phone wait-for-device
    fi
    phone shell 'id -u' 2>/dev/null | tr -d '\r' | grep -qx 0 || {
        echo "ERRO: 'adb root' indisponível. Este protótipo precisa de build userdebug (LineageOS) ou root via adb." >&2
        exit 1
    }
}

# Aspas simples seguras para shell POSIX.
sh_quote() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }

# Preâmbulo executado no shell do Android (mksh/toybox) antes de entrar no chroot.
# Monta /proc, /sys, /dev, /dev/pts, /run e /tmp dentro do rootfs (idempotente).
phone_remote_preamble() {
cat <<EOF
R='$DEVICE_ROOTFS'
setenforce 0 2>/dev/null || true
[ -d "\$R" ] || { echo "ERRO: rootfs não instalado em \$R (rode mobile/scripts/chroot-install.sh)" >&2; exit 1; }
for m in proc sys dev dev/pts; do
    if ! mountpoint -q "\$R/\$m" 2>/dev/null; then
        case "\$m" in
            proc)    mount -t proc proc "\$R/\$m" ;;
            sys)     mount --bind /sys "\$R/\$m" ;;
            dev)     mount --bind /dev "\$R/\$m" ;;
            dev/pts) mount --bind /dev/pts "\$R/\$m" ;;
        esac
    fi
done
mountpoint -q "\$R/run" 2>/dev/null || mount -t tmpfs -o mode=755 tmpfs "\$R/run"
mountpoint -q "\$R/tmp" 2>/dev/null || mount -t tmpfs -o mode=1777 tmpfs "\$R/tmp"
mountpoint -q /dev/shm 2>/dev/null || { mkdir -p /dev/shm; mount -t tmpfs -o mode=1777 tmpfs /dev/shm; }
chmod 1777 "\$R/dev/shm" 2>/dev/null || true
mkdir -p "\$R/run/user/0"; chmod 700 "\$R/run/user/0"
EOF
}

# phone_in_chroot "<comando>" [VAR=valor ...]
# Executa um comando (string única de shell) dentro do rootfs, via stdin do adb shell.
phone_in_chroot() {
    local cmd="$1"; shift
    local env_extra="${*:-}"
    {
        phone_remote_preamble
        cat <<EOF
chroot "\$R" /usr/bin/env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin HOME=/root TERM=linux LANG=C.UTF-8 LC_ALL=C.UTF-8 XDG_RUNTIME_DIR=/run/user/0 $env_extra /bin/bash -c $(sh_quote "$cmd")
rc=\$?
setenforce 1 2>/dev/null || true
exit \$rc
EOF
    } | phone shell sh -s
}
