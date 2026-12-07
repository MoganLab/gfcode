"""Private loopback adapter. Only the parent sees state/code, over pipes."""
import secrets
import socket
import sys
import threading
import time
from urllib.parse import parse_qsl


def callback(conn, host, state):
    deadline = time.monotonic() + 2
    data = bytearray()
    while b"\r\n\r\n" not in data and len(data) < 8192:
        conn.settimeout(max(0.001, deadline - time.monotonic()))
        part = conn.recv(8192 - len(data))
        if not part or time.monotonic() >= deadline:
            return None
        data.extend(part)
    if b"\r\n\r\n" not in data:
        return None
    head = data.partition(b"\r\n\r\n")[0].decode('ascii').split('\r\n')
    method, target, version = head[0].split(' ')
    hosts = [h.partition(':')[2].strip() for h in head[1:]
             if h.partition(':')[0].lower() == 'host']
    path, _, query = target.partition('?')
    if (method != 'GET' or version not in ('HTTP/1.0', 'HTTP/1.1') or
            path != '/callback' or hosts != [host]):
        return None
    pairs = parse_qsl(query, keep_blank_values=True, strict_parsing=True,
                      errors='strict', max_num_fields=32)
    fields = dict(pairs)
    if len(fields) != len(pairs) or not secrets.compare_digest(fields.get('state', ''), state):
        return None
    if 'error' in fields:
        return ''
    code = fields.get('code', '')
    if code and code.isascii() and code.isprintable() and len(code) <= 2048:
        return code
    return None


def main():
    with socket.socket() as listener:
        listener.bind(('127.0.0.1', 0))
        listener.listen(4)
        port = listener.getsockname()[1]
        print(port, flush=True)
        state = sys.stdin.readline().strip()
        if not state:
            return 1
        # Parent closes or dies: release even a partially read connection.
        import os
        def watch_parent():
            sys.stdin.read()
            os._exit(1)
        threading.Thread(target=watch_parent, daemon=True).start()
        deadline = time.monotonic() + 180
        while time.monotonic() < deadline:
            listener.settimeout(max(.001, deadline - time.monotonic()))
            conn, _ = listener.accept()
            with conn:
                try:
                    code = callback(conn, f'127.0.0.1:{port}', state)
                except (OSError, ValueError, TypeError):
                    code = None
                status = b'200 OK' if code is not None else b'400 Bad Request'
                try:
                    conn.sendall(b'HTTP/1.1 ' + status + b'\r\nCache-Control: no-store\r\nConnection: close\r\nContent-Length: 0\r\n\r\n')
                except OSError:
                    pass
                if code is not None:
                    if code:
                        print(code, flush=True)
                        return 0
                    return 1
    return 1


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (OSError, ValueError):
        sys.exit(1)
