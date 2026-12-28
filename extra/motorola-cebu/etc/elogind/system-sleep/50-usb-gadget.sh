#!/bin/sh
# Devuan Mobile - ajustes de suspend/resume (elogind chama com $1=pre|post $2=suspend)
#
# O dwc3 do SM6115 nao completa o halt do controlador quando o gadget USB
# (acm/ecm) esta conectado durante o suspend: dwc3_gadget_run_stop estoura o
# timeout, dwc3_gadget_suspend retorna -EAGAIN e o s2idle falha. Desconectamos
# o UDC antes de suspender e reconectamos depois; o patch do glue
# (dwc3-qcom-legacy) restaura o clock UTMI no resume para o gadget voltar.
UDC=4e00000.usb

case "$1" in
	pre)
		if [ -e "/sys/class/udc/$UDC/soft_connect" ]; then
			echo disconnect > "/sys/class/udc/$UDC/soft_connect" 2>/dev/null || true
		fi
		;;
	post)
		if [ -e "/sys/class/udc/$UDC/soft_connect" ]; then
			echo connect > "/sys/class/udc/$UDC/soft_connect" 2>/dev/null || true
		fi
		;;
esac
exit 0
