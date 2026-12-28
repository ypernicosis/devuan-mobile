#!/usr/bin/env python3
"""Expande uma imagem esparsa do Android (img2simg) para raw no stdout.

Uso: stream_sparse.py imagem.sparse.img | gzip -1 | send_tcp.py IP PORTA
Formato: https://source.android.com/docs/core/ota/tools#sparse-image-format
"""
import struct, sys

MAGIC = 0xED26FF3A
CHUNK_RAW = 0xCAC1
CHUNK_FILL = 0xCAC2
CHUNK_DONT_CARE = 0xCAC3
CHUNK_CRC32 = 0xCAC4

def main():
    if len(sys.argv) != 2:
        sys.exit("uso: stream_sparse.py imagem.sparse.img")
    out = sys.stdout.buffer
    with open(sys.argv[1], 'rb') as f:
        hdr = f.read(28)
        magic, major, minor, fhs, chs, blk_sz, total_blks, total_chunks, _ = struct.unpack('<IHHHHIIII', hdr)
        if magic != MAGIC:
            sys.exit("nao e imagem esparsa Android (magic %#x)" % magic)
        written = 0
        for _ in range(total_chunks):
            ch = f.read(12)
            ctype, reserved, chunk_sz, total_sz = struct.unpack('<HHII', ch)
            data_sz = total_sz - chs
            if ctype == CHUNK_RAW:
                left = data_sz
                while left:
                    buf = f.read(min(left, 1 << 20))
                    if not buf:
                        sys.exit("fim de arquivo inesperado (RAW)")
                    out.write(buf)
                    left -= len(buf)
            elif ctype == CHUNK_FILL:
                val = f.read(4)
                if data_sz > 4:
                    f.seek(data_sz - 4, 1)
                block = val * 1024  # 4 KiB de preenchimento
                left = chunk_sz * blk_sz
                while left:
                    n = min(left, len(block))
                    out.write(block[:n])
                    left -= n
            elif ctype == CHUNK_DONT_CARE:
                zero = b'\0' * 65536
                left = chunk_sz * blk_sz
                while left:
                    n = min(left, len(zero))
                    out.write(zero[:n])
                    left -= n
            elif ctype == CHUNK_CRC32:
                f.seek(data_sz, 1)
            else:
                sys.exit("chunk type desconhecido: %#x" % ctype)
            written += chunk_sz * blk_sz
        if written != total_blks * blk_sz:
            sys.exit("tamanho expandido difere do cabecalho (%d != %d)" % (written, total_blks * blk_sz))
    out.flush()

if __name__ == '__main__':
    main()
