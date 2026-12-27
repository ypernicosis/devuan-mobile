#!/usr/bin/env python3
"""Mostra os campos do cabeçalho de um boot.img Android (AOSP bootimg.h, v0..v2).

Uso: mobile/scripts/bootimg-info.py <boot.img>

Serve para conferir os valores que o boards/motorola-cebu.sh passa ao mkbootimg
(header_version, page_size, offsets, os_version, dtb_size etc.).
Layout seguindo system/tools/mkbootimg/include/bootimg/bootimg.h (structs packed).
"""
import struct
import sys


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    path = sys.argv[1]
    with open(path, "rb") as f:
        data = f.read(4096)

    if data[:8] != b"ANDROID!":
        print("ERRO: magic inválido (esperado 'ANDROID!')", file=sys.stderr)
        return 1

    # struct boot_img_hdr_v0: campos comuns (little-endian, packed)
    (kernel_size, kernel_addr, ramdisk_size, ramdisk_addr, second_size, second_addr,
     tags_addr, page_size, header_version, os_version) = struct.unpack_from("<10I", data, 8)

    fields = [
        ("magic", data[:8].decode()),
        ("kernel_size", f"0x{kernel_size:x} ({kernel_size} bytes)"),
        ("kernel_addr", f"0x{kernel_addr:08x}"),
        ("ramdisk_size", f"0x{ramdisk_size:x} ({ramdisk_size} bytes)"),
        ("ramdisk_addr", f"0x{ramdisk_addr:08x}"),
        ("second_size", f"0x{second_size:x}"),
        ("second_addr", f"0x{second_addr:08x}"),
        ("tags_addr", f"0x{tags_addr:08x}"),
        ("page_size", str(page_size)),
        ("header_version", str(header_version)),
        ("os_version", f"0x{os_version:08x} -> versão {os_version >> 25}."
                       f"{(os_version >> 18) & 0x7f}.{(os_version >> 11) & 0x7f}, "
                       f"patch {os_version >> 4 & 0x7ff:04d}-{os_version & 0xf:02d}"),
    ]
    if header_version >= 1:
        (cmdline,) = struct.unpack_from("512s", data, 64)
        fields.append(("cmdline", cmdline.split(b"\0", 1)[0].decode(errors="replace")))
    if header_version >= 1:
        # Após cmdline[512] (64..575) vêm id[8] (576..607) e extra_cmdline[1024] (608..1631).
        (extra_cmdline,) = struct.unpack_from("1024s", data, 608)
        extra = extra_cmdline.split(b"\0", 1)[0].decode(errors="replace")
        fields.append(("extra_cmdline", extra))
    if header_version == 1:
        (rec_size, rec_off, hdr_size) = struct.unpack_from("<IQI", data, 1632)
        fields += [
            ("recovery_dtbo_size", f"0x{rec_size:x}"),
            ("recovery_dtbo_offset", f"0x{rec_off:x}"),
            ("header_size", str(hdr_size)),
        ]
    elif header_version == 2:
        (rec_size, rec_off, hdr_size) = struct.unpack_from("<IQI", data, 1632)
        (dtb_size, dtb_addr) = struct.unpack_from("<IQ", data, 1648)
        fields += [
            ("recovery_dtbo_size", f"0x{rec_size:x}"),
            ("recovery_dtbo_offset", f"0x{rec_off:x}"),
            ("header_size", str(hdr_size)),
            ("dtb_size", f"0x{dtb_size:x} ({dtb_size} bytes)"),
            ("dtb_addr", f"0x{dtb_addr:08x}"),
        ]
    elif header_version == 0:
        fields.append(("dtb", "header v0 não tem campo DTB (DTB vai anexado ao kernel/ramdisk)"))

    def aligned(n: int) -> int:
        return ((n + page_size - 1) // page_size) * page_size

    total = page_size + aligned(kernel_size) + aligned(ramdisk_size)
    if second_size:
        total += aligned(second_size)
    if header_version == 1:
        total += aligned(rec_size)
    if header_version == 2:
        total += aligned(dtb_size)
    fields.append(("tamanho_calculado", f"{total} bytes "
                   f"({total / 1024 / 1024:.2f} MiB) para page_size={page_size}"))

    width = max(len(k) for k, _ in fields)
    for k, v in fields:
        print(f"{k:<{width}} : {v}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
