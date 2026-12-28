#!/bin/sh
# Devuan Mobile - sensores do Moto G9 Power (cebu) via SSC no ADSP
#
# Sobe dois hexagonrpcd (rootpd e sensorspd) servindo os arquivos de sensores
# do estoque (config/*.json, sns_reg.conf, registry e socinfo) pelo FastRPC, e
# o iio-sensor-proxy compilado com libssc (acelerometro, luz e proximidade).
# Chamado em segundo plano por /etc/init.d/devuan-mobile-msm.
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
PREFIX=/usr/share/qcom/sm6115/Motorola/cebu
LOG=/var/log

# espera o ADSP subir e o serviço Snapdragon Sensor Core aparecer no QRTR
i=0
while [ "$i" -lt 60 ]; do
    if [ -c /dev/fastrpc-adsp ]; then
        if ! command -v qrtr-lookup >/dev/null 2>&1 || \
           timeout 3 qrtr-lookup 2>/dev/null | grep -q "Snapdragon Sensor Core"; then
            break
        fi
    fi
    i=$((i + 1))
    sleep 1
done
sleep 1

pkill -f "while :; do /usr/bin/hexagonrpcd" 2>/dev/null || true
pkill -f "while :; do /usr/libexec/iio-sensor-proxy" 2>/dev/null || true
pkill -x hexagonrpcd 2>/dev/null || true
pkill -f "/usr/libexec/iio-sensor-proxy" 2>/dev/null || true
sleep 0.3

setsid sh -c "while :; do /usr/bin/hexagonrpcd -f /dev/fastrpc-adsp -d adsp -R '$PREFIX' >> '$LOG/hexagonrpcd-rootpd.log' 2>&1; sleep 2; done" >/dev/null 2>&1 < /dev/null &
setsid sh -c "while :; do /usr/bin/hexagonrpcd -f /dev/fastrpc-adsp -d adsp -s -R '$PREFIX' >> '$LOG/hexagonrpcd-sensorspd.log' 2>&1; sleep 2; done" >/dev/null 2>&1 < /dev/null &
sleep 1
setsid sh -c "while :; do /usr/libexec/iio-sensor-proxy >> '$LOG/iio-sensor-proxy.log' 2>&1; sleep 2; done" >/dev/null 2>&1 < /dev/null &

exit 0
