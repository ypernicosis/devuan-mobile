#!/usr/bin/env python3
"""Marca o slot B como bem-sucedido no GPT do Moto G9 Power (cebu) — Linux-only.

Problema: o ABL (bootloader da Motorola) guarda o estado A/B nos bits 48..55 dos
atributos das entradas GPT de boot_a/boot_b. Enquanto o slot não é marcado como
"successful" (bit 54), cada boot normal decrementa o contador de tentativas
(bits 51..53); após 7 boots o slot vira "unbootable" e o celular para de bootar
(mostra "No valid operating system could be found" se o slot A também não tiver
imagem). O Android fazia isso pelo bootctl HAL; no Linux precisamos gravar o GPT.

Este script grava, na cópia primária e na backup do GPT, os atributos de boot_b:
  prioridade 3, active=1, retry=7, successful=1, unbootable=0
preservando os demais bits (inclusive o bit 60 usado pela Motorola) e
recalculando os CRCs da tabela de partições e dos cabeçalhos GPT.

Uso (no aparelho, como root):
    python3 mark-boot-successful.py [--device /dev/mmcblk0] [--partition boot_b]
"""
from __future__ import annotations

import argparse
import os
import struct
import sys
import zlib

ATTR_MASK = 0x00FF000000000000  # bits 48..55: prioridade, active, retry, successful, unbootable
NEW_ATTR_BITS = (
    (3 << 48)   # prioridade 3 (bits 48-49)
    | (1 << 50)  # active
    | (7 << 51)  # retry count 7
    | (1 << 54)  # successful
)  # unbootable (bit 55) = 0


def parse_hdr(h: bytes) -> dict:
    if h[:8] != b"EFI PART":
        raise SystemExit("GPT inválido: assinatura EFI PART ausente")
    d = {}
    d["hdr_size"] = struct.unpack_from("<I", h, 12)[0]
    d["current_lba"] = struct.unpack_from("<Q", h, 24)[0]
    d["backup_lba"] = struct.unpack_from("<Q", h, 32)[0]
    d["pe_lba"] = struct.unpack_from("<Q", h, 72)[0]
    d["num"], d["esz"] = struct.unpack_from("<II", h, 80)
    d["pe_crc"] = struct.unpack_from("<I", h, 88)[0]
    return d


def set_hdr_crc(h: bytes) -> bytes:
    hdr_size = struct.unpack_from("<I", h, 12)[0]
    h = bytearray(h)
    h[16:20] = b"\0\0\0\0"
    crc = zlib.crc32(bytes(h[:hdr_size])) & 0xFFFFFFFF
    struct.pack_into("<I", h, 16, crc)
    return bytes(h)


def decode_attr(attr: int) -> str:
    return (
        f"attr={attr:#018x} prio={(attr >> 48) & 3} active={(attr >> 50) & 1} "
        f"retry={(attr >> 51) & 7} succ={(attr >> 54) & 1} unboot={(attr >> 55) & 1}"
    )


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--device", default="/dev/mmcblk0")
    ap.add_argument("--partition", default="boot_b")
    args = ap.parse_args()

    if os.geteuid() != 0:
        print("ERRO: rode como root (precisa escrever no GPT do eMMC).", file=sys.stderr)
        return 1

    f = open(args.device, "r+b", buffering=0)

    def read_at(off: int, n: int) -> bytes:
        f.seek(off)
        return f.read(n)

    def write_at(off: int, data: bytes) -> None:
        f.seek(off)
        f.write(data)

    ph = read_at(512, 512)
    pd = parse_hdr(ph)
    bh = read_at(pd["backup_lba"] * 512, 512)
    bd = parse_hdr(bh)
    pesz = pd["num"] * pd["esz"]
    pent = bytearray(read_at(pd["pe_lba"] * 512, pesz))
    bent = bytearray(read_at(bd["pe_lba"] * 512, pesz))
    if pent != bent:
        print("AVISO: entradas GPT primária e backup diferem; usando a primária como base.")
    else:
        bent = bytearray(pent)

    idx = None
    for i in range(pd["num"]):
        e = pent[i * pd["esz"] : (i + 1) * pd["esz"]]
        name = e[56:128].decode("utf-16-le").split("\0")[0]
        if name == args.partition:
            idx = i
            old = struct.unpack_from("<Q", e, 48)[0]
            new = (old & ~ATTR_MASK) | NEW_ATTR_BITS
            struct.pack_into("<Q", pent, i * pd["esz"] + 48, new)
            struct.pack_into("<Q", bent, i * pd["esz"] + 48, new)
            print(f"{name}: {decode_attr(old)} -> {decode_attr(new)}")
            break
    if idx is None:
        print(f"ERRO: partição {args.partition} não encontrada no GPT", file=sys.stderr)
        return 1

    pe_crc = zlib.crc32(bytes(pent)) & 0xFFFFFFFF

    ph = bytearray(ph)
    struct.pack_into("<I", ph, 88, pe_crc)
    ph = set_hdr_crc(bytes(ph))

    bh = bytearray(bh)
    struct.pack_into("<I", bh, 88, pe_crc)
    bh = set_hdr_crc(bytes(bh))

    write_at(pd["pe_lba"] * 512, bytes(pent))
    write_at(512, ph)
    write_at(bd["pe_lba"] * 512, bytes(bent))
    write_at(pd["backup_lba"] * 512, bh)
    f.flush()
    os.fsync(f.fileno())

    # Confere o que ficou gravado
    ph2 = read_at(512, 512)
    bh2 = read_at(pd["backup_lba"] * 512, 512)
    pent2 = read_at(pd["pe_lba"] * 512, pesz)
    ok = True
    for tag, h in (("primary", ph2), ("backup", bh2)):
        d = parse_hdr(h)
        hh = bytearray(h[: d["hdr_size"]])
        saved = struct.unpack_from("<I", hh, 16)[0]
        hh[16:20] = b"\0\0\0\0"
        hdr_ok = (zlib.crc32(bytes(hh)) & 0xFFFFFFFF) == saved
        pe_ok = (zlib.crc32(pent2) & 0xFFFFFFFF) == d["pe_crc"]
        print(f"{tag}: hdr_crc_ok={hdr_ok} pe_crc_ok={pe_ok}")
        ok = ok and hdr_ok and pe_ok
    for i in range(pd["num"]):
        e = pent2[i * pd["esz"] : (i + 1) * pd["esz"]]
        name = e[56:128].decode("utf-16-le").split("\0")[0]
        if name in ("boot_a", "boot_b"):
            attr = struct.unpack_from("<Q", e, 48)[0]
            print(f"{name}: {decode_attr(attr)}")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
