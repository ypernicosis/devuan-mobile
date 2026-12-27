#!/usr/bin/env bash
# Devuan Mobile - valida o touchscreen fts_ts do Moto G9 Power no chroot:
#   1. capacidades do dispositivo vistas pelo Android (getevent -lp)
#   2. eventos crus no evdev dentro do Devuan (evtest)
#   3. decodificação pelo libinput dentro do Devuan (mesma pilha usada pelo Phoc/Phosh)
# Os toques são injetados via sendevent em /dev/input/event2 (mesmo caminho do toque físico).
#
# Uso: mobile/scripts/phone-touch-test.sh [saida.log]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
. "$HERE/lib-phone.sh"

LOG="${1:-$ROOT/docs/evidence/touch-test.log}"
mkdir -p "$(dirname "$LOG")"
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT
phone_require_root

# Injeta um toque curto (down -> move 10px -> up) no canto inferior esquerdo (pouco intrusivo no Android).
inject_touch() {
    phone shell 'sleep 4
D=/dev/input/event2
sendevent $D 3 47 0
sendevent $D 3 57 100
sendevent $D 3 48 50
sendevent $D 3 53 100
sendevent $D 3 54 850
sendevent $D 3 58 60
sendevent $D 1 330 1
sendevent $D 0 0 0
sleep 0.3
sendevent $D 3 53 110
sendevent $D 3 54 860
sendevent $D 3 58 70
sendevent $D 0 0 0
sleep 0.3
sendevent $D 3 57 -1
sendevent $D 1 330 0
sendevent $D 0 0 0' >/dev/null 2>&1
}

{
    echo "# Devuan Mobile - teste de touchscreen (fts_ts)"
    echo "# data (UTC): $(date -u +%FT%TZ)"
    echo "# aparelho: $(phone shell 'getprop ro.product.model; getprop ro.product.device' | tr -d '\r' | tr '\n' ' ')"
    echo
    echo "## 1. Android getevent -lp /dev/input/event2 (capacidades do fts_ts)"
    phone shell 'getevent -lp /dev/input/event2' | tr -d '\r' | sed -n '1,24p'
} > "$TMP"

echo "==> [1/3] Iniciando evtest no chroot + toque injetado"
inject_touch &
INJ=$!
phone_in_chroot '
timeout 8 evtest /dev/input/event2 2>&1 | sed -n "1,70p"
true' | tr -d '\r' > "$TMP.evt" || true
wait "$INJ" || true
{
    echo
    echo "## 2. evtest /dev/input/event2 dentro do chroot Devuan (com toque injetado em t≈4s)"
    cat "$TMP.evt"
} >> "$TMP"

echo "==> [2/3] Subindo udevd/eudev dentro do chroot e coletando eventos do libinput"
inject_touch &
INJ=$!
phone_in_chroot '
# (Re)inicia o udevd dentro do chroot para popular /run/udev com os dispositivos de input.
pkill -x udevd 2>/dev/null || true
sleep 0.5
rm -rf /run/udev; mkdir -p /run/udev /run/lock
/usr/sbin/udevd --daemon 2>/tmp/udevd.log || true
sleep 1
udevadm trigger --action=add --subsystem-match=input 2>/dev/null || true
udevadm settle --timeout=5 2>/dev/null || true
echo "udev data (input): $(ls /run/udev/data 2>/dev/null | grep -c "^c13:") dispositivo(s)"
timeout 9 libinput debug-events --device /dev/input/event2 2>&1 | sed -n "1,30p"
pkill -x udevd 2>/dev/null || true
true' | tr -d '\r' > "$TMP.li" || true
wait "$INJ" || true
{
    echo
    echo "## 3. libinput debug-events no chroot Devuan (mesma pilha do Phoc/Phosh)"
    cat "$TMP.li"
} >> "$TMP"

rm -f "$TMP.evt" "$TMP.li"
mv "$TMP" "$LOG"
trap - EXIT
echo "==> Log salvo em: $LOG"
grep -n -E "TOUCH_|BTN_TOUCH|ABS_MT|udev data|Failed|error" "$LOG" | head -30 || true
