#!/usr/bin/env python3
"""OpenAI endpoint for the OAuth access-token propagation regression test."""

import http.server
import json


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def _send(self, status: int, obj: dict) -> None:
        body = json.dumps(obj).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self) -> None:  # noqa: N802 (BaseHTTPRequestHandler API)
        length = int(self.headers.get("content-length") or 0)
        payload = self.rfile.read(length)
        if self.path == '/api/v1/oauth2/token':
            self._send(200, {'access_token': 'B', 'refresh_token': 'rotated', 'expires_in': 3600})
            return
        if self.path.startswith('/models/go-google:'):
            key = self.headers.get('x-goog-api-key', 'missing')
            chunk = {'candidates': [{'content': {'role': 'model', 'parts': [{'text': key}]},
                                     'finishReason': 'STOP'}]}
            if ':streamGenerateContent' in self.path:
                body = ('data: ' + json.dumps(chunk) + '\n\n').encode()
                self.send_response(200)
                self.send_header('Content-Type', 'text/event-stream')
                self.send_header('Content-Length', str(len(body)))
                self.end_headers()
                self.wfile.write(body)
            else:
                self._send(200, chunk)
            return
        model = json.loads(payload).get('model', '')
        if model in ('go-openai', 'go-anthropic'):
            key = self.headers.get('x-api-key') or self.headers.get('Authorization', '')
            if model == 'go-anthropic':
                self._send(200, {'id': 'msg-test', 'type': 'message', 'role': 'assistant',
                                 'model': model, 'stop_reason': 'end_turn',
                                 'content': [{'type': 'text', 'text': key}],
                                 'usage': {'input_tokens': 1, 'output_tokens': 1}})
            else:
                self._send(200, {'id': 'chat-test', 'model': model, 'choices': [{
                    'message': {'role': 'assistant', 'content': key}, 'finish_reason': 'stop'}]})
            return
        if self.headers.get("Authorization") != "Bearer stub-access-token-2":
            self._send(401, {"error": {"message": "expired access token"}})
            return
        self._send(200, {
            "id": "chatcmpl-oauth-refresh",
            "object": "chat.completion",
            "created": 1,
            "model": "kimi-for-coding",
            "choices": [{
                "index": 0,
                "message": {"role": "assistant", "content": "PlainOK:stub-access-token-2"},
                "finish_reason": "stop",
            }],
            "usage": {"prompt_tokens": 1, "completion_tokens": 1, "total_tokens": 2},
        })

    def log_message(self, *args) -> None:
        pass


def main() -> None:
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    print("PORT:%d" % server.server_address[1], flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
