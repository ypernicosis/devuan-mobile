#!/usr/bin/env bash
# Devuan Mobile - executa a sessão Phosh (headless/pixman) dentro do chroot no telefone
# e captura um screenshot com grim. Serve como teste de fumaça da UI móvel no aparelho.
#
# Uso: mobile/scripts/chroot-run-phosh-headless.sh [saida.png]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
. "$HERE/lib-phone.sh"

OUT="${1:-$ROOT/build/phone-phosh-headless.png}"
mkdir -p "$(dirname "$OUT")"
phone_require_root

echo "==> Iniciando Phosh headless (WLR_BACKENDS=headless, WLR_RENDERER=pixman) no chroot do aparelho"
phone_in_chroot '
export XDG_RUNTIME_DIR=/run/user/0 WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 WLR_RENDERER=pixman
export XDG_CURRENT_DESKTOP=Phosh:GNOME
rm -f /run/user/0/phosh.log /run/user/0/phoc.log /run/user/0/osk.log /tmp/phosh-headless.png
setsid /usr/local/bin/devuan-mobile-session >/tmp/session.log 2>&1 &
for i in $(seq 1 45); do
    sleep 1
    grep -q "Phosh ready" /run/user/0/phosh.log 2>/dev/null && break
done
if ! grep -q "Phosh ready" /run/user/0/phosh.log 2>/dev/null; then
    echo "ERRO: Phosh não ficou pronto a tempo" >&2
    echo "--- phoc.log"; tail -15 /run/user/0/phoc.log 2>/dev/null || true
    echo "--- phosh.log"; tail -15 /run/user/0/phosh.log 2>/dev/null || true
    echo "--- session.log"; tail -15 /tmp/session.log 2>/dev/null || true
    exit 1
fi
echo "phosh: $(grep -m1 "Phosh ready" /run/user/0/phosh.log)"
sleep 6
WAYLAND_DISPLAY=wayland-0 timeout 30 grim /tmp/phosh-headless.png
ls -l /tmp/phosh-headless.png
' | tr -d '\r'

echo "==> Capturando screenshot"
phone pull "$DEVICE_ROOTFS/tmp/phosh-headless.png" "$OUT" | tail -1

# Limpeza dos processos da sessão (padrões ancorados para não matar o próprio shell)
phone_in_chroot 'pkill -f "^/usr/libexec/gsd-" 2>/dev/null; pkill -x phosh 2>/dev/null; pkill -x squeekboard 2>/dev/null; pkill -x phosh-osk-stub 2>/dev/null; pkill -x phoc 2>/dev/null; pkill -f "^/usr/local/bin/devuan-mobile-session" 2>/dev/null; pkill -x dbus-run-session 2>/dev/null; pkill -x dbus-daemon 2>/dev/null; true' >/dev/null 2>&1 || true

echo "==> Screenshot salvo em: $OUT"
file "$OUT" 2>/dev/null || true
