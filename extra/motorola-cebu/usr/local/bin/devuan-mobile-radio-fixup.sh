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
btmac="$(printf '%s\n' "$cmdline" | sed -n 's/.*androidboot\.btmacaddr=\([0-9A-Fa-f:]\{17\}\).*/\1/p' | head -n1)"
drv=/sys/bus/serial/drivers/hci_uart_qca

# espera o Wi-Fi (mesmo combo) subir e o hci0 existir
i=0
while [ ! -d /sys/class/bluetooth/hci0 ] && [ "$i" -lt 150 ]; do
    i=$((i + 1))
    sleep 0.2
done
sleep 1

if [ -e "$drv/serial0-0" ]; then
    echo serial0-0 > "$drv/unbind" 2>/dev/null || true
    sleep 0.3
    echo serial0-0 > "$drv/bind" 2>/dev/null || true
    sleep 1
fi

# O bind acima dispara o setup do hci_qca (QCA Product ID, download de
# cmbtfw12.tlv/cmnv12.bin; ~1 s) e deixa o hci0 em DOWN RAW.
sleep 4

# `btmgmt public-addr` (além de gravar o BD_ADDR da cmdline, já que o padrão
# do NVM é 39:50:12:00:40:02) é o que efetivamente liga o hci0 depois do
# setup: `hciconfig hci0 up` sozinho retorna EOPNOTSUPP (95) e deixa o
# controlador em DOWN RAW. O bluetoothd precisa estar rodando. Logo após o
# bind o mgmt ainda não responde (o comando btmgmt pendura); isso só se
# resolve depois de ~100-170 s de uptime (expiração do estado do probe que
# falhou no boot). Esperamos até 175 s e então o btmgmt responde na hora,
# baixa o firmware de novo e sobe o hci0 para UP RUNNING.
while [ "$(cut -d. -f1 /proc/uptime)" -lt 175 ]; do sleep 3; done

up=0
hciconfig hci0 2>/dev/null | grep -q "UP RUNNING" && up=1
if [ "$up" = 0 ] && [ -n "$btmac" ] && command -v btmgmt >/dev/null 2>&1; then
    i=0
    while [ "$i" -lt 3 ]; do
        if timeout -k 1 10 btmgmt public-addr "$btmac" >/dev/null 2>&1; then
            echo "btmgmt public-addr $btmac ok (uptime $(cut -d. -f1 /proc/uptime)s)"
            break
        fi
        sleep 5
        i=$((i + 1))
        hciconfig hci0 2>/dev/null | grep -q "UP RUNNING" && break
    done
fi
sleep 1

if hciconfig hci0 2>/dev/null | grep -q "UP RUNNING"; then
    echo "hci0 UP RUNNING ($(timeout 4 hciconfig hci0 2>/dev/null | sed -n '2p' | tr -s ' \t' ' '))"
else
    echo "AVISO: hci0 nao ficou UP RUNNING"
fi

exit 0
