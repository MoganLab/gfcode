#!/usr/bin/env python3
"""Loopback endpoint stub for gfcode-go-cn Completions and Responses."""

import json
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit


LOG = sys.argv[1]


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    retried = False

    def _scenario(self, method):
        case = Path(LOG + '.case')
        if not case.exists():
            return None
        with open(LOG + '.trace', 'a', encoding='utf-8') as trace:
            trace.write(method)
        return case.read_text(encoding='utf-8').strip()

    def _member_tip(self, case):
        self.close_connection = True
        key = 'fixture-next' if case == 'refresh' else 'fixture-access'
        if (self.path != '/team/api/v1/oauth2/gfcode_member_tip'
                or self.headers.get('authorization') != 'Bearer ' + key
                or self.headers.get('accept') != 'application/json'
                or self.headers.get_all('model') or self.headers.get('x-test')):
            self.send_error(400)
            return
        if case == 'timeout':
            time.sleep(3)
            try:
                self._reply(json.dumps(dict(code=0, data=dict(message='late'))))
            except (BrokenPipeError, ConnectionResetError):
                pass
            return
        if case == 'cancel':
            time.sleep(0.5)
        if case == 'invalid':
            return self._reply('{')
        if case == 'redirect':
            self.send_response(302)
            self.send_header('Location', '/team/api/v1/oauth2/gfcode_member_tip?redirected')
            self.send_header('Content-Length', '0')
            self.end_headers()
            return
        text = {'empty': '  ', 'large': 'x' * 65536, 'B': '配置 B'}.get(case, '配置 A')
        status = {'401': 401, '403': 403, '404': 404, 'missing-fail': 403}.get(case, 200)
        self._reply(json.dumps(dict(code=0, success=case != 'failed', message='成功',
                                    data=dict(message=text))), status=status)

    def _reply(self, body, content_type="application/json", status=200):
        data = body.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        case = self._scenario('G')
        if case:
            return self._member_tip(case)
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
                  self.headers.get_all('model', []), self.headers.get('x-test')]
        if query.get('lane') == ['test'] and not Handler.retried:
            Handler.retried = True
            with open(LOG + '.retry', 'w', encoding='utf-8') as out:
                json.dump(record, out)
            self.send_error(503)
            return
        with open(LOG, "w", encoding="utf-8") as out:
            out.write(json.dumps(record) + "\n")
        model = payload.get('model')
        if not parsed.path.startswith("/team/gfcode/v1/"):
            self.send_error(404)
            return
        if "model" in query:
            self.send_error(400)
            return
        case = self._scenario('P')
        if case in ('partial', 'tool'):
            tool = case == 'tool'
            if parsed.path.endswith('/responses'):
                event = (dict(type='response.output_item.done', output_index=0,
                              item=dict(type='function_call', id='call1', name='read', arguments='{}'))
                         if tool else dict(type='response.output_text.delta', delta='部分'))
            else:
                delta = (dict(tool_calls=[dict(index=0, id='call1', type='function',
                                               function=dict(name='read', arguments='{}'))])
                         if tool else dict(content='部分'))
                event = dict(choices=[dict(delta=delta)])
            return self._reply('data: ' + json.dumps(event) + '\n\n', 'text/event-stream', 403)
        if case == 'refresh' and record[3]:
            case = 'expired'
        if case:
            status, error = {
                'direct': (401, dict(type='4051', message='直接提示')),
                'missing': (403, dict(type=4051)),
                'missing-fail': (401, dict(type=4051)),
                'daily': (403, dict(type='4050', message='每日限额')),
                'expired': (401, dict(type='invalid_token', message='token expired')),
                'ordinary': (403, 'forbidden'),
                'rate': (429, dict(type=4051)),
                'gateway401': (401, 'token invalid or quota exceeded'),
            }.get(case, (403, 'token invalid or quota exceeded'))
            return self._reply(json.dumps(dict(error=error)), status=status)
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
