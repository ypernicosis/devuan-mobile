#!/usr/bin/env bash
# Devuan Mobile - ferramenta de troca de OS no Moto G9 Power (cebu, slot _b)
#
# Subcomandos:
#   status                 mostra slot ativo, bateria, artefatos e backups
#   backup                 salva boot_a e boot_b atuais em build/backup/ (via adb root)
#   test-boot              reinicia no bootloader e tenta `fastboot boot` (NÃO grava nada)
#   flash-kernel           grava build/devuan-mobile-cebu-boot.img no boot_b (com backup)
#   flash-rootfs-internal  APAGA A PARTIÇÃO userdata (dados do Android!) e grava o rootfs
#                          ext4 nela; em seguida grava o kernel no boot_b
#   rollback               restaura o boot_b stock salvo em build/backup/boot_b-stock.img
#
# Requisitos: adb (Android no ar, depuração USB autorizada), fastboot, build/*.img.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
. "$HERE/lib-phone.sh"

FASTBOOT="${FASTBOOT:-fastboot}"
if [ -n "${ANDROID_SERIAL:-}" ]; then FB_CMD=("$FASTBOOT" -s "$ANDROID_SERIAL"); else FB_CMD=("$FASTBOOT"); fi
BOOTIMG="${BOOTIMG:-$ROOT/build/devuan-mobile-cebu-boot.img}"
if [ -z "${ROOTFSIMG:-}" ]; then
    # prefere a imagem esparsa (menor, ideal para fastboot); senão a raw
    if [ -f "$ROOT/build/devuan-mobile-cebu-rootfs.sparse.img" ]; then
        ROOTFSIMG="$ROOT/build/devuan-mobile-cebu-rootfs.sparse.img"
    else
        ROOTFSIMG="$ROOT/build/devuan-mobile-cebu-rootfs.img"
    fi
fi
BACKUP_DIR="$ROOT/build/backup"
MIN_BATTERY="${MIN_BATTERY:-30}"

fb() { "${FB_CMD[@]}" "$@"; }

battery_level() {
    phone shell 'dumpsys battery | awk "\$1==\"level:\"{print \$2}"' 2>/dev/null | tr -d '\r\n'
}

require_android() {
    phone_require_root
}

check_battery() {
    local min="$1" lvl
    if ! phone get-state >/dev/null 2>&1; then
        echo "==> Bateria: não verificável (aparelho fora do adb; assumindo carga suficiente)"
        return 0
    fi
    lvl="$(battery_level || echo 0)"
    echo "==> Bateria: ${lvl}% (mínimo para esta operação: ${min}%)"
    if [ "${lvl:-0}" -lt "$min" ]; then
        echo "ERRO: bateria abaixo de ${min}%. Carregue o aparelho e tente de novo." >&2
        exit 1
    fi
}

android_slot() {
    local s
    s="$(phone shell getprop ro.boot.slot_suffix 2>/dev/null | tr -d '\r\n')"
    echo "${s#_}"
}

in_fastboot() {
    fb devices 2>/dev/null | awk '{print $2}' | grep -qx fastboot
}

wait_fastboot() {
    local i=0
    echo -n "==> Aguardando o aparelho entrar no fastboot"
    while [ "$i" -lt 60 ]; do
        if in_fastboot; then echo " (ok)"; return 0; fi
        echo -n "."; sleep 1; i=$((i + 1))
    done
    echo
    echo "ERRO: aparelho não apareceu no fastboot. Segure Power + Volume Baixo para entrar manualmente." >&2
    exit 1
}

reboot_to_bootloader() {
    require_android
    echo "==> Reiniciando no bootloader (fastboot)"
    phone reboot bootloader >/dev/null 2>&1 || true
    sleep 3
    wait_fastboot
    fb getvar current-slot 2>&1 | grep -E "current-slot" || true
}

reboot_from_fastboot() {
    echo "==> Reiniciando o aparelho (fastboot reboot)"
    fb reboot >/dev/null 2>&1 || true
}

ensure_fastboot() {
    if in_fastboot; then
        echo "==> Aparelho já está no fastboot"
        return 0
    fi
    reboot_to_bootloader
}

backup_partition() {
    local slot="$1"
    local name="boot_${slot}"
    local out tmp
    mkdir -p "$BACKUP_DIR"
    out="$BACKUP_DIR/${name}-stock.img"
    tmp="/data/local/tmp/${name}-backup.img"
    if [ -f "$out" ] && [ "$(wc -c < "$out" | tr -d ' ')" -ge 33554432 ]; then
        echo "==> Backup de ${name} já existe: $out"
        return 0
    fi
    require_android
    echo "==> Fazendo backup de /dev/block/by-name/${name} via adb"
    phone shell "set -e; setenforce 0 2>/dev/null || true; dd if=/dev/block/by-name/${name} of='${tmp}' bs=1m 2>/dev/null; setenforce 1 2>/dev/null || true; stat -c %s '${tmp}'"
    phone pull "$tmp" "$out" | tail -1
    phone shell "rm -f '${tmp}'" >/dev/null 2>&1 || true
    local sz
    sz="$(wc -c < "$out" | tr -d ' ')"
    if [ "$sz" -lt 33554432 ]; then
        echo "ERRO: backup de ${name} ficou pequeno demais ($sz bytes)" >&2
        exit 1
    fi
    echo "==> Backup salvo: $out ($sz bytes)"
    shasum -a 256 "$out" | tee "$out.sha256"
}

cmd_status() {
    echo "== Devuan Mobile - status"
    if phone get-state >/dev/null 2>&1; then
        echo "Android: conectado (serial $(phone get-serialno 2>/dev/null | tr -d '\r'))"
        echo "Slot ativo: _$(android_slot 2>/dev/null || echo '?')"
        echo "Bateria: $(battery_level 2>/dev/null || echo '?')%"
    else
        echo "Android: não conectado via adb"
    fi
    if in_fastboot; then echo "fastboot: conectado"; else echo "fastboot: não conectado"; fi
    echo
    echo "Artefatos:"
    for f in "$BOOTIMG" "$ROOTFSIMG" "$ROOT/build/devuan-mobile-cebu-initramfs.cpio.gz" "$ROOT/build/kernel/Image.gz" "$ROOT/build/kernel/sm6115-motorola-cebu-dsbj.dtb"; do
        [ -f "$f" ] && printf '  %-60s %s\n' "$f" "$(du -h "$f" | cut -f1)" || printf '  %-60s (ausente)\n' "$f"
    done
    echo
    echo "Backups:"
    for f in "$BACKUP_DIR"/boot_*-stock.img; do
        [ -f "$f" ] && printf '  %-60s %s\n' "$f" "$(du -h "$f" | cut -f1)" || true
    done
    [ -f "$BACKUP_DIR/boot_b-stock.img" ] || echo "  (nenhum backup de boot_b ainda - rode: $0 backup)"
}

cmd_backup() {
    local slot
    slot="$(android_slot)"
    echo "==> Slot ativo: _${slot}"
    backup_partition "$slot"
    if [ "$slot" = b ]; then backup_partition a; else backup_partition b; fi
}

cmd_test_boot() {
    [ -f "$BOOTIMG" ] || { echo "ERRO: $BOOTIMG ausente; rode mobile/scripts/build-bootimg.sh" >&2; exit 1; }
    check_battery 25
    local out
    echo "==> Teste NÃO destrutivo: fastboot boot $(basename "$BOOTIMG") (nada é gravado)"
    ensure_fastboot
    set +e
    out="$(fb boot "$BOOTIMG" 2>&1)"
    local rc=$?
    set -e
    echo "$out" | tail -6
    if [ "$rc" -ne 0 ] || echo "$out" | grep -qiE "FAILED|not allowed|unknown command|error"; then
        echo "==> O bootloader recusou 'fastboot boot' (comum em Motorola). Nada foi gravado."
        echo "    Use '$0 flash-kernel' para gravar no boot_b (com backup e rollback)."
        if in_fastboot; then reboot_from_fastboot; fi
        return 1
    fi
    echo "==> Kernel enviado; o aparelho deve estar inicializando o Devuan Mobile (initramfs)."
    echo "    Console USB ACM: veja /dev/cu.usbmodem* no Mac (ex.: screen /dev/cu.usbmodemXXXX 115200)."
    echo "    Para voltar ao Android: segure Power (+ Volume Baixo se necessário) ou '$0 rollback' após reiniciar no bootloader."
}

cmd_flash_kernel() {
    [ -f "$BOOTIMG" ] || { echo "ERRO: $BOOTIMG ausente; rode mobile/scripts/build-bootimg.sh" >&2; exit 1; }
    check_battery "$MIN_BATTERY"
    local slot
    slot="$(android_slot)"
    [ "$slot" = b ] || echo "AVISO: slot ativo é _${slot}; esta ferramenta grava em boot_b (slot _b)."
    backup_partition b
    ensure_fastboot
    echo "==> Gravando $(basename "$BOOTIMG") em boot_b"
    fb flash boot_b "$BOOTIMG" 2>&1 | tail -4
    echo "==> Kernel gravado em boot_b. Para voltar ao Android: '$0 rollback' (com o aparelho no bootloader)."
    reboot_from_fastboot
}

cmd_flash_rootfs_internal() {
    if [ "${1:-}" != "--erase-userdata" ]; then
        cat >&2 <<EOF
ERRO: este comando APAGA TODOS OS DADOS DO ANDROID (partição userdata: apps, fotos,
      mensagens, Signal, apps bancários etc.) e grava o rootfs Devuan no lugar.
      Se você tem certeza, rode:
          $0 flash-rootfs-internal --erase-userdata
      Alternativa sem apagar dados: use um microSD com a imagem rootfs (dd).
EOF
        exit 2
    fi
    [ -f "$ROOTFSIMG" ] || { echo "ERRO: $ROOTFSIMG ausente; rode mobile/scripts/make-rootfs-image.sh" >&2; exit 1; }
    [ -f "$BOOTIMG" ] || { echo "ERRO: $BOOTIMG ausente; rode mobile/scripts/build-bootimg.sh" >&2; exit 1; }
    check_battery 50
    backup_partition b
    ensure_fastboot
    echo "==> APAGANDO userdata e gravando $(basename "$ROOTFSIMG") (pode levar alguns minutos)"
    fb flash userdata "$ROOTFSIMG" 2>&1 | tail -4
    echo "==> Gravando kernel em boot_b"
    fb flash boot_b "$BOOTIMG" 2>&1 | tail -4
    reboot_from_fastboot
}

cmd_rollback() {
    local img="$BACKUP_DIR/boot_b-stock.img"
    [ -f "$img" ] || { echo "ERRO: backup $img não encontrado (rode '$0 backup' antes)" >&2; exit 1; }
    if ! in_fastboot; then
        if phone get-state >/dev/null 2>&1; then
            reboot_to_bootloader
        else
            echo "ERRO: aparelho não está no fastboot nem no adb. Segure Power + Volume Baixo e tente de novo." >&2
            exit 1
        fi
    fi
    echo "==> Restaurando boot_b stock a partir de $(basename "$img")"
    fb flash boot_b "$img" 2>&1 | tail -4
    reboot_from_fastboot
    echo "==> Rollback concluído; o Android deve iniciar normalmente."
}

sub="${1:-status}"; shift || true
case "$sub" in
    status) cmd_status ;;
    backup) cmd_backup ;;
    test-boot) cmd_test_boot ;;
    flash-kernel) cmd_flash_kernel ;;
    flash-rootfs-internal) cmd_flash_rootfs_internal "$@" ;;
    rollback) cmd_rollback ;;
    *) echo "Uso: $0 {status|backup|test-boot|flash-kernel|flash-rootfs-internal --erase-userdata|rollback}" >&2; exit 2 ;;
esac
