#!/usr/bin/env python3
"""Console USB ACM do Moto G9 Power (initramfs/rootfs: agetty ou shell em /dev/ttyGS0).

No macOS o gadget ACM aparece como /dev/cu.usbmodemXXXX. Este utilitário abre a
porta em modo raw 115200 8N1, envia um comando (ou apenas escuta) e imprime a
saída até um marcador de fim ou timeout.

Uso:
  mobile/scripts/phone-usb-console.py                       # só escuta por 15 s
  mobile/scripts/phone-usb-console.py --cmd 'dmesg | tail -40'
  mobile/scripts/phone-usb-console.py --device /dev/cu.usbmodem1234 --timeout 20
"""
from __future__ import annotations

import argparse
import glob
import os
import select
import sys
import termios
import time
import tty


def find_device(explicit: str | None) -> str:
    if explicit:
        return explicit
    for pat in ("/dev/cu.usbmodem*", "/dev/tty.usbmodem*", "/dev/cu.usbserial*"):
        cands = sorted(glob.glob(pat))
        if cands:
            return cands[0]
    sys.exit("ERRO: nenhum /dev/cu.usbmodem* encontrado. O aparelho está em modo gadget ACM?")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--device", default=None)
    ap.add_argument("--cmd", default=None, help="comando a enviar (uma linha)")
    ap.add_argument("--timeout", type=float, default=15.0)
    ap.add_argument("--baud", type=int, default=115200)
    ap.add_argument("--marker", default="__DV_DONE__")
    args = ap.parse_args()

    dev = find_device(args.device)
    fd = os.open(dev, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    try:
        attrs = termios.tcgetattr(fd)
        tty.setraw(fd, termios.TCSANOW)
        speed = getattr(termios, f"B{args.baud}", termios.B115200)
        attrs = termios.tcgetattr(fd)
        attrs[4] = attrs[5] = speed
        attrs[2] |= termios.CLOCAL | termios.CREAD
        termios.tcsetattr(fd, termios.TCSANOW, attrs)
    except Exception as e:  # noqa: BLE001
        print(f"AVISO: não consegui configurar termios em {dev}: {e}", file=sys.stderr)

    def drain(wait: float) -> bytes:
        out = b""
        end = time.time() + wait
        while time.time() < end:
            r, _, _ = select.select([fd], [], [], 0.2)
            if not r:
                continue
            try:
                chunk = os.read(fd, 4096)
            except BlockingIOError:
                continue
            if not chunk:
                break
            out += chunk
        return out

    # descarta lixo pendente (prompt do getty, ecos antigos)
    drain(0.3)

    if args.cmd:
        # desliga o eco do terminal para não confundir o marcador com o comando ecoado
        os.write(fd, b"stty -echo 2>/dev/null\n")
        drain(0.3)
        # monta o marcador via printf para que o texto digitado não contenha o marcador literal
        marker_cmd = "printf '%s%s%s\\n' '" + args.marker[:5] + "' '" + args.marker[5:] + "' ''"
        payload = f"\n{args.cmd}\n{marker_cmd}\n".encode()
        os.write(fd, payload)
        buf = b""
        end = time.time() + args.timeout
        while time.time() < end:
            r, _, _ = select.select([fd], [], [], 0.2)
            if not r:
                continue
            try:
                chunk = os.read(fd, 4096)
            except BlockingIOError:
                continue
            if not chunk:
                continue
            buf += chunk
            if args.marker.encode() in buf:
                break
        text = buf.decode(errors="replace")
        # remove o eco do comando/marcador e normaliza CR
        lines = []
        for line in text.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
            if args.marker in line or line.strip() == args.cmd.strip():
                continue
            lines.append(line)
        print("\n".join(lines).strip())
    else:
        data = drain(args.timeout)
        sys.stdout.write(data.decode(errors="replace").replace("\r\n", "\n").replace("\r", "\n"))

    os.close(fd)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
