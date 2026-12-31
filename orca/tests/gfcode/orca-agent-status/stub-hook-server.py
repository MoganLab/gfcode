#!/usr/bin/env python3
"""Stub Orca agent hook server for the orca-agent-status E2E test.

Binds a free port, prints `PORT:<port>` on stdout, then records every
POST to /hook/pi as a line `<hook_event_name>` in the file given as argv[1].
"""

import http.server
import json
import socket
import sys
import threading


def main():
    log_path = sys.argv[1]
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    sock.bind(("127.0.0.1", 0))
    host, port = sock.getsockname()
    sock.listen(8)
    sock.settimeout(120)
    print(f"PORT:{port}", flush=True)

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_POST(self):  # noqa: N802
            length = int(self.headers.get("Content-Length", "0"))
            body = self.rfile.read(length) if length else b"{}"
            try:
                payload = json.loads(body.decode("utf-8")).get("payload", {})
                event = payload.get("hook_event_name", "unknown")
            except Exception:
                event = "parse-error"
            with open(log_path, "a", encoding="utf-8") as f:
                f.write(event + "\n")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(b"{}")

        def log_message(self, *args):
            pass

    server = http.server.HTTPServer(("127.0.0.1", port), Handler, bind_and_activate=False)
    server.socket = sock
    server.serve_forever()


if __name__ == "__main__":
    main()
