#!/bin/sh
# Devuan Mobile - ajustes tardios de rádio do Moto G9 Power (cebu)
#
# 1) Wi-Fi: o ath10k_snoc não lê a cmdline Android "wifimacaddr=" e o DTS
#    não traz local-mac-address, então o driver sorteia um MAC aleatório a
#    cada boot. Aplicamos o primeiro MAC de wifimacaddr= na wlan0 ainda down.
# 2) Bluetooth: o combo WCN3950/WCN3990 só responde ao hci_qca depois que o
#    Wi-Fi (ath10k) sobe e o chip está alimentado; o probe do kernel ocorre
#    cedo demais e esgota os 3 retries ("command 0xfc00 tx timeout"). Depois
#    que a wlan0 aparece, refazemos o bind do serdev serial0-0 no
#    hci_uart_qca, gravamos o BD_ADDR de androidboot.btmacaddr= e ligamos o
#    controlador (o download de cmbtfw12.tlv/cmnv12.bin às vezes precisa de
#    mais de uma tentativa por "QCA TLV response size mismatch").
#
# Roda em segundo plano, chamado por /etc/init.d/devuan-mobile-msm.

PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
LOG=/var/log/devuan-mobile-radio-fixup.log
exec >> "$LOG" 2>&1

echo "== radio-fixup $(date -u +%FT%TZ)"
cmdline="$(cat /proc/cmdline 2>/dev/null)"

# --- 1. Wi-Fi MAC ---------------------------------------------------------
wifimac="$(printf '%s\n' "$cmdline" | sed -n 's/.*wifimacaddr=\([0-9A-Fa-f:]\{17\}\)[^ ]*.*/\1/p' | head -n1)"
if [ -n "$wifimac" ]; then
    i=0
    while [ ! -d /sys/class/net/wlan0 ] && [ "$i" -lt 100 ]; do
        i=$((i + 1))
        sleep 0.2
    done
    if [ -d /sys/class/net/wlan0 ]; then
        # a wlan0 é registrada antes do ath10k terminar ("invalid MAC address;
        # choosing random"); espera 3 s para o MAC aleatório ser aplicado e só
        # então grava o MAC da cmdline (wlan0 ainda down).
        sleep 3
        ip link set wlan0 down 2>/dev/null || true
        ip link set dev wlan0 address "$wifimac" && echo "wlan0 MAC = $wifimac"
        ip link set wlan0 up 2>/dev/null || true
    fi
fi

# --- 2. Bluetooth WCN3950 -------------------------------------------------
# O probe do hci_qca no boot ocorre cedo demais (esgota os 3 retries antes do
# combo ser alimentado pelo Wi-Fi) e deixa o hci0 DOWN RAW. Depois que a
# wlan0 sobe, paramos o bluetoothd, refazemos o bind do serdev serial0-0
# (novo setup baixa qca/cmbtfw12.tlv + qca/cmnv12.bin), subimos o bluetoothd
# de novo e gravamos o BD_ADDR da cmdline com `btmgmt public-addr` — que é o
# que efetivamente liga o hci0 (hciconfig up sozinho dá EOPNOTSUPP). Se o
# mgmt ainda estiver preso (acontece logo após o rebind), tentamos de novo a
# cada 8 s até ~320 s de uptime; a partir daí o btmgmt responde na hora.
btmac="$(printf '%s\n' "$cmdline" | sed -n 's/.*androidboot\.btmacaddr=\([0-9A-Fa-f:]\{17\}\).*/\1/p' | head -n1)"
drv=/sys/bus/serial/drivers/hci_uart_qca

i=0
while [ ! -d /sys/class/bluetooth/hci0 ] && [ "$i" -lt 150 ]; do
    i=$((i + 1))
    sleep 0.2
done
sleep 1

[ -x /etc/init.d/bluetooth ] && /etc/init.d/bluetooth stop >/dev/null 2>&1 || true
sleep 0.5

if [ -e "$drv/serial0-0" ]; then
    echo serial0-0 > "$drv/unbind" 2>/dev/null || true
    sleep 0.3
    echo serial0-0 > "$drv/bind" 2>/dev/null || true
    sleep 1
fi

# O bind dispara o setup do hci_qca (QCA Product ID, download de
# cmbtfw12.tlv/cmnv12.bin; ~1 s). Espera terminar antes de falar com o mgmt.
sleep 4

[ -x /etc/init.d/bluetooth ] && /etc/init.d/bluetooth start >/dev/null 2>&1 || true
sleep 3

is_up() { hciconfig hci0 2>/dev/null | grep -q "UP RUNNING"; }
try_btmgmt() {
    [ -n "$btmac" ] && command -v btmgmt >/dev/null 2>&1 || return 1
    timeout -k 1 "$1" btmgmt public-addr "$btmac" >/dev/null 2>&1
}

up=0
i=0
while [ "$i" -lt 2 ]; do
    is_up && { up=1; break; }
    if try_btmgmt 8; then echo "btmgmt public-addr $btmac ok (uptime $(cut -d. -f1 /proc/uptime)s)"; break; fi
    sleep 3
    is_up && { up=1; break; }
    i=$((i + 1))
done

if ! is_up; then
    while [ "$(cut -d. -f1 /proc/uptime)" -lt 320 ]; do
        sleep 8
        if try_btmgmt 8; then echo "btmgmt public-addr $btmac ok (fallback, uptime $(cut -d. -f1 /proc/uptime)s)"; break; fi
        is_up && break
    done
fi
sleep 1

if is_up; then
    echo "hci0 UP RUNNING (uptime $(cut -d. -f1 /proc/uptime)s, $(timeout 4 hciconfig hci0 2>/dev/null | sed -n '2p' | tr -s ' \t' ' '))"
else
    echo "AVISO: hci0 nao ficou UP RUNNING (uptime $(cut -d. -f1 /proc/uptime)s)"
fi

exit 0
