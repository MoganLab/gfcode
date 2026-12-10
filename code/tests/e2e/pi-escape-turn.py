"""POSIX PTY regression. From the repo root: python3 code/tests/e2e/pi-escape-turn.py"""
import fcntl
import http.server
import json
import os
from pathlib import Path
import pty
import select
import struct
import subprocess
import tempfile
import termios
import threading
import time


def exercise(root, mode):
    ready = threading.Event()
    release = threading.Event()
    requests = []
    pidfile = root / 'pids'
    late = root / 'unexpected'

    def tool(index, command):
        return {'index': index, 'type': 'function', 'id': f'call_{index}', 'function': {
            'name': 'bash', 'arguments': json.dumps({'command': command})}}

    class Provider(http.server.BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_POST(self):
            body = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
            requests.append(body['messages'])
            self.send_response(200)
            self.send_header('Content-Type', 'text/event-stream')
            self.end_headers()

            def chunk(delta, reason=None):
                payload = {'choices': [{'index': 0, 'delta': delta, 'finish_reason': reason}]}
                self.wfile.write(f'data: {json.dumps(payload)}\n\n'.encode())
                self.wfile.flush()

            try:
                if len(requests) > 1:
                    chunk({'content': 'SECONDANSWER'}, 'stop')
                elif mode != 'command':
                    chunk({'content': 'FIRST_ANSWER\n'})
                    ready.set()
                    release.wait(8)
                    chunk({'content': 'STALEANSWER'})
                    chunk({'tool_calls': [tool(0, f'touch {late}')]}, 'tool_calls')
                else:
                    cmd = f'''sh -c 'sleep 8 & echo $$ $! > "{pidfile}"; wait; touch "{late}"' '''
                    chunk({'tool_calls': [tool(0, cmd), tool(1, f'touch {late}')]}, 'tool_calls')
                self.wfile.write(b'data: [DONE]\n\n')
            except (BrokenPipeError, ConnectionResetError):
                pass  # Expected for the cancelled stream.

    server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Provider)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    url = f'http://127.0.0.1:{server.server_port}/v1'
    (root / 'models/local').mkdir(parents=True)
    for filename, value in {
        'models/providers.json': ['local'],
        'models/local.json': {'name': 'local', 'baseUrl': url, 'api': 'openai-completions', 'models': ['model']},
        'models/local/model.json': {'id': 'model', 'name': 'model', 'baseUrl': url, 'contextWindow': 32000, 'maxTokens': 256},
        'auth.json': {'local': {'type': 'api_key', 'key': 'local-test'}},
    }.items():
        (root / filename).write_text(json.dumps(value))
    master, slave = pty.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack('HHHH', 32, 100, 0, 0))
    proc = subprocess.Popen(['gf', 'pi', '--provider', 'local', '--model', 'model', '--no-skills',
                             '--session-dir', str(root / 'sessions'), '--no-prompt-history', '--tools', 'bash', *(['--plan'] if mode == 'plan' else [])],
                            stdin=slave, stdout=slave, stderr=slave, start_new_session=True,
                            env={**os.environ, 'PI_CODING_AGENT_DIR': str(root), 'TERM': 'xterm-256color'})
    os.close(slave)
    screen = bytearray()

    def until(condition, timeout=8):
        end = time.monotonic() + timeout
        while not condition():
            assert time.monotonic() < end, f'{mode}: timed out: {screen[-400:]!r}'
            if select.select([master], [], [], .02)[0]:
                screen.extend(os.read(master, 65536))

    def submit(text):
        os.write(master, text)
        until(lambda: text in screen)
        os.write(master, b'\r')

    try:
        until(lambda: b'(local) model' in screen)
        submit(b'/review README.md' if mode == 'review' else b'first_question')
        if mode != 'command':
            until(ready.is_set)
            time.sleep(.1)
        else:
            until(lambda: pidfile.exists() and len(pidfile.read_text().split()) == 2)
        os.write(master, b'\x1b')
        until(lambda: b'Aborted' in screen, .75)
        submit(b'second_question')
        until(lambda: b'SECONDANSWER' in screen, 2)
        release.set()
        time.sleep(.2)
        while select.select([master], [], [], 0)[0]:
            screen.extend(os.read(master, 65536))
        assert len(requests) == 2 and 'second_question' in str(requests[1][-1])
        if mode != 'review':
            assert 'first_question' in str(requests[1])
        assert b'STALEANSWER' not in screen and b'retrying with fallback prompt' not in screen
        assert not late.exists(), 'unexpected tool execution after cancellation'
        if pidfile.exists():
            for pid in map(int, pidfile.read_text().split()):
                state = subprocess.run(['ps', '-o', 'stat=', '-p', str(pid)], capture_output=True).stdout.strip()
                assert not state or state.startswith(b'Z'), f'{pid} is still running: {state!r}'
        print(f'PASS: {mode}: Esc, next turn, no stale output or tool')
    finally:
        release.set()
        proc.terminate()
        proc.wait(3)
        os.close(master)
        server.shutdown()
        server.server_close()


if __name__ == '__main__':
    for case in ('stream', 'command', 'plan', 'review'):
        with tempfile.TemporaryDirectory() as directory:
            exercise(Path(directory), case)
