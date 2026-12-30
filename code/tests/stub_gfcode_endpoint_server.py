#!/usr/bin/env python3
"""Loopback endpoint stub for gfcode-go-cn Completions and Responses."""

import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit


LOG = sys.argv[1]


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    retried = False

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
        if (self.path != '/team/api/v1/oauth2/gfcode_models'
                or self.headers.get('authorization') != 'Bearer fixture-access'
                or self.headers.get_all('model')):
            self.send_error(403)
            return
        models = [dict(id=model, object='model', name=name,
                       api=api, reasoning=False, thinkingLevelMap={'off': 'off'},
                       input=['text'], contextWindow=4096, maxTokens=128)
                  for model, name, api in [
                      ('gateway/v2/model:fast', '模型 V2', 'openai-completions'),
                      ('team%2Fmodel-v2', 'Responses', 'openai-responses')]]
        self._reply(json.dumps({'object': 'list', 'data': models}))

    def do_POST(self):
        parsed = urlsplit(self.path)
        query = parse_qs(parsed.query, keep_blank_values=True)
        length = int(self.headers.get("content-length", 0))
        payload = json.loads(self.rfile.read(length) or b"{}")
        record = [self.path, payload.get('model'), bool(payload.get('stream')),
                  self.headers.get('authorization') == 'Bearer fixture-access',
                  self.headers.get_all('model', []), self.headers.get('x-test'),
                  self.headers.get('user-agent'), self.headers.get_all('user-agent', [])]
        if query.get('lane') == ['test'] and not Handler.retried:
            Handler.retried = True
            with open(LOG + '.retry', 'w', encoding='utf-8') as out:
                json.dump(record, out)
            self.send_error(503)
            return
        with open(LOG + '.all', 'a', encoding='utf-8') as out:
            out.write(json.dumps(record) + "\n")
        with open(LOG, "w", encoding="utf-8") as out:
            out.write(json.dumps(record) + "\n")
        model = payload.get('model')
        if not parsed.path.startswith("/team/gfcode/v1/"):
            self.send_error(404)
            return
        if "model" in query:
            self.send_error(400)
            return
        if parsed.path.endswith("/chat/completions"):
            if payload.get("stream"):
                self._reply('data: {"choices":[{"delta":{"content":"PONG"},"finish_reason":null}]}\n\ndata: [DONE]\n\n', "text/event-stream")
            else:
                self._reply(json.dumps({"id": "chat", "model": model,
                    "choices": [{"message": {"role": "assistant", "content": "PONG"}, "finish_reason": "stop"}],
                    "usage": {"prompt_tokens": 1, "completion_tokens": 1, "total_tokens": 2}}))
        elif parsed.path.endswith("/responses"):
            if payload.get("stream"):
                events = [
                    ("response.created", {"type": "response.created", "response": {"status": "in_progress"}}),
                    ("response.output_item.added", {"type": "response.output_item.added", "output_index": 0, "item": {"type": "message", "id": "m", "role": "assistant", "content": []}}),
                    ("response.output_text.delta", {"type": "response.output_text.delta", "output_index": 0, "content_index": 0, "item_id": "m", "delta": "PONG"}),
                    ("response.output_item.done", {"type": "response.output_item.done", "output_index": 0, "item": {"type": "message", "id": "m", "role": "assistant", "content": [{"type": "output_text", "text": "PONG"}]}}),
                    ("response.completed", {"type": "response.completed", "response": {"status": "completed", "usage": {"input_tokens": 1, "output_tokens": 1}}}),
                ]
                body = "".join("event: %s\ndata: %s\n\n" % (name, json.dumps(event)) for name, event in events)
                self._reply(body, "text/event-stream")
            else:
                self._reply(json.dumps({"id": "resp", "object": "response", "status": "completed",
                    "output": [{"type": "message", "role": "assistant", "content": [{"type": "output_text", "text": "PONG"}]}],
                    "usage": {"input_tokens": 1, "output_tokens": 1}}))
        else:
            self.send_error(404)

    def log_message(self, *_args):
        pass


server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
print("PORT:%d" % server.server_address[1], flush=True)
server.serve_forever()
