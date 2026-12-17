#!/usr/bin/env python3
"""Deterministic HTTP error responses for the four Pi streaming protocols."""

import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


def _last_user_text(payload):
    messages = payload.get("messages")
    if isinstance(messages, list):
        for item in reversed(messages):
            if isinstance(item, dict) and item.get("role") == "user":
                content = item.get("content", "")
                if isinstance(content, str):
                    return content
                if isinstance(content, list):
                    return "".join(
                        part.get("text", "")
                        for part in content
                        if isinstance(part, dict)
                    )

    items = payload.get("input")
    if isinstance(items, list):
        for item in reversed(items):
            if isinstance(item, dict) and item.get("role") == "user":
                content = item.get("content", "")
                if isinstance(content, str):
                    return content
                if isinstance(content, list):
                    return "".join(
                        part.get("text", "")
                        for part in content
                        if isinstance(part, dict)
                    )

    contents = payload.get("contents")
    if isinstance(contents, list) and contents:
        parts = contents[-1].get("parts", [])
        return "".join(
            part.get("text", "") for part in parts if isinstance(part, dict)
        )
    return ""


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def _reply(self, status, payload):
        body = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _reply_sse(self, events):
        body = "".join("data: %s\n\n" % json.dumps(event) for event in events)
        body += "data: [DONE]\n\n"
        encoded = body.encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Content-Length", str(len(encoded)))
        self.end_headers()
        self.wfile.write(encoded)

    def do_POST(self):  # noqa: N802
        length = int(self.headers.get("content-length", 0) or 0)
        try:
            payload = json.loads(self.rfile.read(length) or b"{}")
        except Exception:
            payload = {}
        scenario = _last_user_text(payload)
        false_positive = "false-positive" in scenario

        if self.path.endswith("/messages"):
            error = {
                "type": "authentication_error" if false_positive else "invalid_request_error",
                "message": "prompt is too long: 10001 tokens > 10000 maximum",
            }
            self._reply(400, {"type": "error", "error": error})
            return

        if self.path.endswith("/chat/completions"):
            if scenario == "usage-success":
                self._reply_sse([
                    {"choices": [{"index": 0, "delta": {"content": "ok"}}]},
                    {"choices": [{"index": 0, "delta": {}, "finish_reason": "stop"}]},
                    {"choices": [], "usage": {
                        "prompt_tokens": 120,
                        "completion_tokens": 45,
                        "total_tokens": 165,
                        "prompt_tokens_details": {
                            "cached_tokens": 80,
                            "cache_write_tokens": 0,
                        },
                    }},
                ])
                return
            error = {
                "type": "invalid_request_error",
                "code": "invalid_request_error" if false_positive else "context_length_exceeded",
                "message": "context length request rejected" if false_positive else "maximum context length is 8192 tokens",
            }
            self._reply(400, {"error": error})
            return

        if self.path.rstrip("/").endswith("/responses"):
            error = {
                "type": "invalid_request_error",
                "code": "invalid_request" if false_positive else "context_length_exceeded",
                "message": "context length request rejected" if false_positive else "maximum context length is 8192 tokens",
            }
            self._reply(400, {"error": error})
            return

        if "streamGenerateContent" in self.path:
            error = {
                "code": 400,
                "status": "INVALID_ARGUMENT",
                "message": "The input token count is invalid" if false_positive else "The input token count (9000) exceeds the maximum number of tokens allowed (8192).",
            }
            self._reply(400, {"error": error})
            return

        self._reply(404, {"error": {"message": "unknown endpoint"}})

    def log_message(self, *_args):
        pass


if __name__ == "__main__":
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    print("PORT:%d" % server.server_address[1], flush=True)
    server.serve_forever()
