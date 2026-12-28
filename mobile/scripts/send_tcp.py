#!/usr/bin/env python3
"""Envia o stdin para IP:PORTA via TCP (usado no fluxo de instalacao do rootfs).

Uso: ... | send_tcp.py IP PORTA
"""
import socket, sys

def main():
    if len(sys.argv) != 3:
        sys.exit("uso: send_tcp.py IP PORTA")
    host, port = sys.argv[1], int(sys.argv[2])
    s = socket.create_connection((host, port), timeout=30)
    s.settimeout(None)
    total = 0
    try:
        while True:
            buf = sys.stdin.buffer.read(1 << 20)
            if not buf:
                break
            s.sendall(buf)
            total += len(buf)
    finally:
        try:
            s.shutdown(socket.SHUT_WR)
        except OSError:
            pass
        s.close()
    print("enviados %d bytes" % total, file=sys.stderr)

if __name__ == '__main__':
    main()
