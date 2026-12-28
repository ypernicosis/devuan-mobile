#!/usr/bin/env bash
# Devuan Mobile - gera uma imagem vbmeta mínima e válida (64 KiB) para o modo Linux-only.
#
# O ABL do cebu sempre passa por avb_slot_verify (LoadImageAndAuthVB2). Se a
# partição vbmeta_b estiver zerada/ inválida o resultado é
# AVB_SLOT_VERIFY_RESULT_ERROR_INVALID_METADATA, que NÃO é tolerado nem com o
# bootloader desbloqueado — o celular deixa de bootar. Uma vbmeta válida sem
# descritores e com flags=3 (verity/verification desabilitadas) faz o ABL
# aceitar o boot do kernel Linux e remove as impressões digitais do Android.
#
# Saída: build/vbmeta-linux-64k.img
# Uso: mobile/scripts/make-linux-vbmeta.sh
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
OUT="${OUT:-$ROOT/build/vbmeta-linux-64k.img}"
mkdir -p "$ROOT/build/tools" "$(dirname "$OUT")"

AVBTOOL="${AVBTOOL:-}"
if [ -z "$AVBTOOL" ]; then
    if command -v avbtool >/dev/null 2>&1; then
        AVBTOOL="$(command -v avbtool)"
    elif [ -f "$ROOT/build/tools/avbtool.py" ]; then
        AVBTOOL="$ROOT/build/tools/avbtool.py"
    else
        echo "==> Baixando avbtool.py do AOSP para build/tools/"
        python3 - "$ROOT/build/tools/avbtool.py" <<'PY'
import base64, sys, urllib.request
url = "https://android.googlesource.com/platform/external/avb/+/refs/heads/main/avbtool.py?format=TEXT"
raw = urllib.request.urlopen(url, timeout=60).read()
open(sys.argv[1], "wb").write(base64.b64decode(raw))
PY
        AVBTOOL="$ROOT/build/tools/avbtool.py"
    fi
fi

python3 "$AVBTOOL" make_vbmeta_image --output "$OUT" --flags 3 --padding_size 65536
python3 "$AVBTOOL" info_image --image "$OUT" | head -12
ls -lh "$OUT"
shasum -a 256 "$OUT" | tee "$OUT.sha256"
