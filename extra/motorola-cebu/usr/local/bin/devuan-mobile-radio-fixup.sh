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

# --- 1b. Hora via NTP (RTC sem bateria; fake-hwclock restaura a ultima hora) ---
if command -v ntpdate >/dev/null 2>&1; then
    i=0
    while [ "$i" -lt 8 ]; do
        if timeout -k 2 10 ntpdate -b pool.ntp.org >> "$LOG" 2>&1; then
            echo "hora sincronizada via NTP: $(date -u)"
            break
        fi
        i=$((i + 1))
        sleep 3
    done
fi

# --- 2. Bluetooth WCN3950 -------------------------------------------------
# O combo WCN so responde ao hci_qca depois que o Wi-Fi (ath10k) o alimenta;
# o probe do boot falha e deixa o hci0 em DOWN RAW.  O BD_ADDR vem do DT
# (local-bd-address), entao basta refazer o bind do serdev depois que o
# Wi-Fi subiu, esperar o setup QCA (cmbtfw12.tlv/cmnv12.bin) e subir o
# bluetoothd. Repete ate ~300 s de uptime se necessario.
drv=/sys/bus/serial/drivers/hci_uart_qca
bt_uptime() { cut -d. -f1 /proc/uptime; }
is_up() { hciconfig hci0 2>/dev/null | grep -q "UP RUNNING"; }
hci_state() { hciconfig hci0 2>/dev/null | sed -n '3p' | tr -s ' \t' ' '; }
hci_bdaddr() { hciconfig hci0 2>/dev/null | sed -n '2p' | sed 's/.*BD Address: //; s/ .*//'; }

bt_cycle() {
    i=0
    while [ ! -d /sys/class/bluetooth/hci0 ] && [ "$i" -lt 100 ]; do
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
    fi
    # espera o hci0 existir e sair de INIT (setup QCA com retry interno)
    i=0
    while [ "$i" -lt 100 ]; do
        if [ -d /sys/class/bluetooth/hci0 ] && ! hci_state | grep -q INIT; then
            break
        fi
        i=$((i + 1))
        sleep 0.2
    done
    echo "bt: pos-bind estado '$(hci_state)' bdaddr '$(hci_bdaddr)' (uptime $(bt_uptime)s)"
    [ -x /etc/init.d/bluetooth ] && /etc/init.d/bluetooth start >/dev/null 2>&1 || true
    sleep 3
}

bt_cycle
i=0
while ! is_up && [ "$(bt_uptime)" -lt 300 ]; do
    echo "bt: ainda nao UP RUNNING (uptime $(bt_uptime)s, estado '$(hci_state)', bdaddr '$(hci_bdaddr)'); nova tentativa"
    bt_cycle
    i=$((i + 1))
done

if is_up; then
    echo "hci0 UP RUNNING (uptime $(bt_uptime)s, BD Address $(hci_bdaddr), $(timeout 4 hciconfig hci0 2>/dev/null | sed -n '2p' | tr -s ' \t' ' '))"
else
    echo "AVISO: hci0 nao ficou UP RUNNING (uptime $(bt_uptime)s, estado '$(hci_state)', bdaddr '$(hci_bdaddr)')"
fi

exit 0
