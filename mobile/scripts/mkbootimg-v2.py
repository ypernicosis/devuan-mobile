#!/usr/bin/env python3
"""Empacota um boot.img Android com cabeçalho v1 ou v2 (AOSP bootimg.h) para o Moto G9 Power.

Layout do cabeçalho v2 (packed, little-endian, 1660 bytes, página de 4096):
  0    magic[8] "ANDROID!"
  8    kernel_size, kernel_addr
  16   ramdisk_size, ramdisk_addr
  24   second_size, second_addr
  32   tags_addr, page_size
  40   header_version, os_version
  48   name[16]
  64   cmdline[512]
  576  id[8] (sha256 de kernel+ramdisk+second+dtb, 8 words; campo informativo,
             o bootloader desbloqueado não valida; o stock usava SHA-1)
  608  extra_cmdline[1024]
  1632 recovery_dtbo_size (u32), recovery_dtbo_offset (u64), header_size (u32)
  1648 dtb_size (u32), dtb_addr (u64)

Uso:
  mkbootimg-v2.py --kernel Image.gz --ramdisk initramfs.cpio.gz --dtb dsbj.dtb \\
      --cmdline "console=tty0 ..." -o boot.img
"""
import argparse
import hashlib
import struct
import sys

PAGE = 4096


def pad(data: bytes, page: int = PAGE) -> bytes:
    rem = len(data) % page
    return data + (b"\0" * (page - rem) if rem else b"")


def encode_os_version(version: str, patch_level: str) -> int:
    major, minor, patch = (int(x) for x in version.split("."))
    parts = [int(x) for x in patch_level.split("-")]
    year, month = parts[0], parts[1]
    return ((major & 0x7F) << 25) | ((minor & 0x7F) << 18) | ((patch & 0x7F) << 11) | \
           (((year - 2000) & 0x7FF) << 4) | (month & 0xF)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--kernel", required=True)
    ap.add_argument("--ramdisk", required=True)
    ap.add_argument("--dtb")
    ap.add_argument("--second")
    ap.add_argument("--cmdline", default="")
    ap.add_argument("--name", default="")
    ap.add_argument("--base", type=lambda x: int(x, 0), default=0)
    ap.add_argument("--kernel_offset", type=lambda x: int(x, 0), default=0x00008000)
    ap.add_argument("--ramdisk_offset", type=lambda x: int(x, 0), default=0x01000000)
    ap.add_argument("--second_offset", type=lambda x: int(x, 0), default=0)
    ap.add_argument("--tags_offset", type=lambda x: int(x, 0), default=0x00000100)
    ap.add_argument("--dtb_offset", type=lambda x: int(x, 0), default=0x01F00000)
    ap.add_argument("--pagesize", type=int, default=4096)
    ap.add_argument("--header_version", type=int, default=2)
    ap.add_argument("--os_version", default="16.0.0")
    ap.add_argument("--os_patch_level", default="2026-01")
    ap.add_argument("-o", "--output", required=True)
    args = ap.parse_args()

    if args.header_version not in (1, 2):
        sys.exit("apenas header_version 1 ou 2 são suportados")
    page = args.pagesize

    kernel = open(args.kernel, "rb").read()
    ramdisk = open(args.ramdisk, "rb").read()
    dtb = open(args.dtb, "rb").read() if args.dtb else b""
    second = open(args.second, "rb").read() if args.second else b""

    cmdline = args.cmdline.encode()
    if len(cmdline) > 511:
        sys.exit("cmdline longa demais (máx. 511 bytes)")
    name = args.name.encode()[:16]

    os_version = encode_os_version(args.os_version, args.os_patch_level)

    digest = hashlib.sha256(kernel + ramdisk + second + dtb).digest()
    boot_id = struct.unpack("<8I", digest)

    cmdline_buf = cmdline.ljust(512, b"\0")
    extra_cmdline_buf = b"\0" * 1024
    name_buf = name.ljust(16, b"\0")

    header_size = 1660 if args.header_version == 2 else 1648
    hdr = bytearray()
    hdr += b"ANDROID!"
    hdr += struct.pack("<10I",
                       len(kernel), args.base + args.kernel_offset,
                       len(ramdisk), args.base + args.ramdisk_offset,
                       len(second), args.base + args.second_offset,
                       args.base + args.tags_offset, page,
                       args.header_version, os_version)
    hdr += name_buf
    hdr += cmdline_buf
    hdr += struct.pack("<8I", *boot_id)
    hdr += extra_cmdline_buf
    # recovery_dtbo_size=0, recovery_dtbo_offset=0, header_size
    hdr += struct.pack("<IQI", 0, 0, header_size)
    if args.header_version == 2:
        hdr += struct.pack("<IQ", len(dtb), args.base + args.dtb_offset)
    assert len(hdr) == header_size, (len(hdr), header_size)

    out = bytearray()
    out += pad(bytes(hdr), page)
    out += pad(kernel, page)
    out += pad(ramdisk, page)
    if second:
        out += pad(second, page)
    if args.header_version == 2 and dtb:
        out += pad(dtb, page)

    with open(args.output, "wb") as f:
        f.write(out)

    print(f"boot.img v{args.header_version} gerado: {args.output} ({len(out)} bytes, {len(out)/1024/1024:.2f} MiB)")
    print(f"  kernel {len(kernel)} bytes @ 0x{args.base + args.kernel_offset:08x}")
    print(f"  ramdisk {len(ramdisk)} bytes @ 0x{args.base + args.ramdisk_offset:08x}")
    if args.header_version == 2:
        print(f"  dtb {len(dtb)} bytes @ 0x{args.base + args.dtb_offset:08x}")
    print(f"  page_size {page}, os_version 0x{os_version:08x} ({args.os_version}, patch {args.os_patch_level})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
