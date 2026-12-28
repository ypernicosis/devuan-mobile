#!/bin/sh
# Devuan Mobile - re-probe tardio do áudio LPASS/WCD937x (cebu)
#
# O va_macro (a730000.codec) é sondado ~3 s depois do ADSP subir. Nesse
# instante o AFE do ADSP ainda responde 0x16 ao voto de clock
# (AFE_CMD_REMOTE_LPASS_CORE_HW_VOTE_REQUEST, cmd 0x100f4) e o probe falha
# com -110 ("AFE failed to vote (4)"). Com o ADSP já assentado, forçar um
# novo probe de a730000.codec faz o va_macro, rx/tx macros, os barramentos
# SoundWire, o codec WCD937x e a placa de som ("Motorola Moto G9 Power")
# subirem em cascata. Ver docs/UI.md e docs/STATUS.md.
#
# Roda em segundo plano, chamado por /etc/init.d/devuan-mobile-msm.

PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
LOG=/var/log/devuan-mobile-audio-probe.log
exec >> "$LOG" 2>&1

echo "== audio-probe $(date -u +%FT%TZ)"
# deixa o primeiro probe do kernel falhar e o ADSP terminar de subir
sleep 8

i=0
while [ "$i" -lt 20 ]; do
    if grep -q "Motorola Moto G9 Power" /proc/asound/cards 2>/dev/null; then
        echo "placa de som pronta (tentativa $i, uptime $(cut -d. -f1 /proc/uptime)s)"
        exit 0
    fi
    echo a730000.codec > /sys/bus/platform/drivers_probe 2>/dev/null || true
    sleep 2
    i=$((i + 1))
done

if grep -q "Motorola Moto G9 Power" /proc/asound/cards 2>/dev/null; then
    echo "placa de som pronta (uptime $(cut -d. -f1 /proc/uptime)s)"
else
    echo "AVISO: placa de som nao apareceu (uptime $(cut -d. -f1 /proc/uptime)s)"
fi
exit 0
