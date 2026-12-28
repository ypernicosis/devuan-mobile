#!/usr/bin/env python3
"""Envia o stdin para IP:PORTA via TCP (usado no fluxo de instalacao do rootfs).

Uso: ... | send_tcp.py IP PORTA [INTERFACE]
Em macOS, informe a interface (ex.: en8) para forcar a rota pelo USB ECM
(IP_BOUND_IF), porque pode haver outra rota 169.254/16 na Wi-Fi.
"""
import platform, socket, struct, sys

IP_BOUND_IF = 25  # macOS

def main():
    if len(sys.argv) not in (3, 4):
        sys.exit("uso: send_tcp.py IP PORTA [INTERFACE]")
    host, port = sys.argv[1], int(sys.argv[2])
    iface = sys.argv[3] if len(sys.argv) == 4 else None
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    if iface:
        if platform.system() == 'Darwin':
            idx = socket.if_nametoindex(iface)
            s.setsockopt(socket.IPPROTO_IP, IP_BOUND_IF, struct.pack('I', idx))
        else:
            s.setsockopt(socket.SOL_SOCKET, socket.SO_BINDTODEVICE, iface.encode())
    s.settimeout(15)
    s.connect((host, port))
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
