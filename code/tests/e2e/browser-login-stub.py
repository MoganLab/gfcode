"""Exercise both front ends without a desktop, model, or real credential."""
import base64
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit
from urllib.request import urlopen


class Provider(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        assert urlsplit(self.path).path == '/oauth2-login.html'
        fields = parse_qs(urlsplit(self.path).query)
        self.server.redirect = fields['redirect_uri'][0]
        self.server.challenge = fields['code_challenge'][0]
        suffix = '&error=access_denied' if self.server.deny else '&code=test'
        urlopen(self.server.redirect + '?state=' + fields['state'][0] + suffix, timeout=3).close()
        self.send_response(204)
        self.end_headers()

    def do_POST(self):
        assert self.path == '/api/v1/oauth2/token'
        fields = parse_qs(self.rfile.read(int(self.headers['Content-Length'])).decode())
        assert fields['redirect_uri'] == [self.server.redirect] and fields['code'] == ['test']
        digest = hashlib.sha256(fields['code_verifier'][0].encode()).digest()
        assert base64.urlsafe_b64encode(digest).decode().rstrip('=') == self.server.challenge
        self.server.count += 1
        self.send_response(200)
        self.end_headers()
        self.wfile.write(json.dumps(dict(access_token='fixture-access-' + str(self.server.count),
                                         refresh_token='fixture-refresh', expires_in=3600)).encode())


def main(gf):
    with tempfile.TemporaryDirectory() as tmp, ThreadingHTTPServer(('127.0.0.1', 0), Provider) as server:
        server.count = 0
        server.deny = False
        threading.Thread(target=server.serve_forever, daemon=True).start()
        browser = Path(__file__).resolve()
        env = dict(os.environ, GF_CONFIG_DIR=tmp, BROWSER=f'{sys.executable} "{browser}" browse')
        models = Path(tmp, 'models')
        models.mkdir()
        (models / 'gfcode-go-cn.json').write_text(json.dumps({'baseUrl': f'http://127.0.0.1:{server.server_port}'}))

        def run(args, expected=0):
            result = subprocess.run([gf, *args], env=env, capture_output=True, timeout=20)
            output = result.stdout + result.stderr
            assert b'fixture-access-' not in output and b'fixture-refresh' not in output and b'/callback?' not in output
            assert result.returncode == expected, output[-2000:]
            return output

        login = ['pi', 'auth', 'login', '--provider', 'gfcode-go-cn']
        run(login + ['--key', 'x'], 1)
        run(login + ['--oauth'])
        assert server.count == 1
        run(['eval', '''(import (liii tui) (liii string) (liii time) (liii pi app interactive app)
            (liii pi app interactive app-login) (liii pi app interactive state))
            (define app (make-pi-app :terminal (make-virtual-terminal :width 90 :height 24)
              :handler (lambda args #t) :provider "gfcode-go-cn" :model "unchanged"))
            (pi-app-submit-login! app "/login")
            (unless (string-contains? (string-join (component-render (pi-app-active-selector app) 90) "\\n") "✓ configured") (error "missing CLI credential"))
            (component-handle-input (pi-app-active-selector app) 'enter)
            (let loop ((n 0)) (when (and (< n 200) (pi-app-active-selector app))
              (pi-app-poll-events! app) (sleep .05) (loop (+ n 1))))
            (when (pi-app-active-selector app) (error "worker timeout"))
            (unless (equal? (pi-app-model app) "unchanged") (error "model changed"))'''])
        assert server.count == 2
        run(['eval', '''(import (liii os) (liii pi ai auth))
            (unless (equal? (pi-resolve-provider-key "gfcode-go-cn" (pi-load-auth (getenv "GF_CONFIG_DIR")))
                     (string-append "fixture-" "access-2")) (error "TUI credential not readable"))'''])
        server.deny = True
        run(login + ['--oauth'], 1)
        assert server.count == 2
        server.deny = False
        auth = Path(tmp, 'auth.json')
        auth.unlink()
        auth.mkdir()
        run(login + ['--oauth'], 1)
        assert server.count == 3
        server.shutdown()


if __name__ == '__main__':
    if sys.argv[1] == 'browse':
        urlopen(sys.argv[2], timeout=5).close()
    else:
        main(sys.argv[1])
