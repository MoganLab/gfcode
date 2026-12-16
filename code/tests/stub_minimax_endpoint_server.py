#!/usr/bin/env python3
"""Loopback endpoint stub for minimax-cn Anthropic-compatible messages."""

import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit


LOG = sys.argv[1]


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def _reply(self, body, content_type="application/json"):
        data = body.encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        with open(LOG + '.gets', 'a', encoding='utf-8') as out:
            print(self.path, file=out)
        self.send_error(403)

    def do_POST(self):
        parsed = urlsplit(self.path)
        length = int(self.headers.get("content-length", 0))
        payload = json.loads(self.rfile.read(length) or b"{}")
        # 协议层按 Anthropic 规范发 x-api-key（MiniMax 两种头都接受）
        record = [self.path, payload.get('model'), bool(payload.get('stream')),
                  self.headers.get("x-api-key") == 'fixture-access',
                  payload.get('output_config', {}).get('effort'),
                  'thinking' in payload, payload.get('max_tokens')]
        with open(LOG, "w", encoding="utf-8") as out:
            out.write(json.dumps(record) + "\n")
        model = payload.get('model')
        if not parsed.path.endswith("/v1/messages"):
            self.send_error(404)
            return
        if payload.get("stream"):
            events = [
                ("message_start", {"type": "message_start", "message": {"id": "msg_mm", "type": "message", "role": "assistant", "model": model, "usage": {"input_tokens": 1, "output_tokens": 0}}}),
                ("content_block_start", {"type": "content_block_start", "index": 0, "content_block": {"type": "text", "text": ""}}),
                ("content_block_delta", {"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": "PONG"}}),
                ("content_block_stop", {"type": "content_block_stop", "index": 0}),
                ("message_delta", {"type": "message_delta", "delta": {"stop_reason": "end_turn"}, "usage": {"output_tokens": 1}}),
                ("message_stop", {"type": "message_stop"}),
            ]
            body = "".join("event: %s\ndata: %s\n\n" % (name, json.dumps(event)) for name, event in events)
            self._reply(body, "text/event-stream")
        else:
            self._reply(json.dumps({"id": "msg_mm", "type": "message", "role": "assistant", "model": model,
                "content": [{"type": "text", "text": "PONG"}],
                "stop_reason": "end_turn",
                "usage": {"input_tokens": 1, "output_tokens": 1}}))

    def log_message(self, *_args):
        pass


server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
print("PORT:%d" % server.server_address[1], flush=True)
server.serve_forever()