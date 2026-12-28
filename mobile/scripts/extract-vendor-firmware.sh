#!/usr/bin/env bash
# Devuan Mobile - extrai do telefone (via adb root) os firmware proprietários
# necessários ao kernel mainline no Moto G9 Power (cebu):
#   - /vendor/firmware/focaltech_ts_fw_dsbj.bin  (touchscreen FT8006S_AA)
#   - /vendor/firmware/FT8006U_Pramboot.bin     (opcional)
#   - arquivos do Adreno 610 / modem / etc. em /vendor/firmware (opcional)
#
# GPU (Adreno 610): o zap shader NÃO fica em /vendor/firmware; no aparelho ele está
# dividido em a610_zap.mdt + a610_zap.b00..b02 dentro da partição modem_b (ext4,
# diretório /image). O kernel mainline pede um único arquivo
# /lib/firmware/qcom/sm6115/Motorola/cebu/a610_zap.mbn. Para gerá-lo no host:
#   1) montar modem_b (ou adb pull de /vendor/firmware_mnt/image/a610_zap.*);
#   2) compilar linux-msm/pil-squasher (pil-squasher.c);
#   3) ./pil-squasher a610_zap.mbn a610_zap.mdt
#   4) copiar a610_zap.mbn para build/firmware/vendor/qcom/sm6115/Motorola/cebu/.
# O build-initramfs.sh e o make-rootfs-image.sh incluem tudo de build/firmware/vendor.
# (O firmware do touch também precisa estar no initramfs: o driver embutido faz probe
# antes do switch_root.)
#
# Os arquivos NÃO são versionados no repositório (licença Motorola); ficam em
# build/firmware/vendor/ e são copiados para build/rootfs/firmware/ (ou para a
# imagem rootfs) por mobile/scripts/make-rootfs-image.sh.
#
# Uso: mobile/scripts/extract-vendor-firmware.sh
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
. "$HERE/lib-phone.sh"

OUT="$ROOT/build/firmware/vendor"
mkdir -p "$OUT/qcom/sm6115/Motorola/cebu"
phone_require_root

echo "==> Extraindo firmware de /vendor/firmware do aparelho para $OUT"
for f in focaltech_ts_fw_dsbj.bin FT8006U_Pramboot.bin; do
    if phone shell "[ -f /vendor/firmware/$f ]" 2>/dev/null; then
        phone pull "/vendor/firmware/$f" "$OUT/$f" | tail -1
    else
        echo "AVISO: /vendor/firmware/$f não existe no aparelho"
    fi
done

# Firmware do touch no caminho esperado pelo driver (firmware-name do DTS)
if [ -f "$OUT/focaltech_ts_fw_dsbj.bin" ]; then
    cp "$OUT/focaltech_ts_fw_dsbj.bin" "$OUT/qcom/sm6115/Motorola/cebu/focaltech_ts_fw_dsbj.bin"
fi

# Adreno 610 zap shader / GPU (opcional, para acelerar o Phosh no futuro)
phone shell 'for f in a610_zap.mbn a615_zap.mbn; do [ -f /vendor/firmware/$f ] && echo $f; done' 2>/dev/null | tr -d '\r' | while read -r g; do
    [ -n "$g" ] || continue
    phone pull "/vendor/firmware/$g" "$OUT/qcom/sm6115/Motorola/cebu/$g" 2>/dev/null | tail -1 || true
done

echo "==> Arquivos extraídos:"
( cd "$OUT" && find . -type f -exec ls -l {} \; -exec shasum -a 256 {} \; )
