"""Local-only OAuth token endpoint; stdout is only used for the port handshake."""
import json
from http.server import HTTPServer, BaseHTTPRequestHandler
from urllib.parse import parse_qs


class TokenHandler(BaseHTTPRequestHandler):
    def do_POST(self):
        data = parse_qs(self.rfile.read(int(self.headers['Content-Length'])).decode(), strict_parsing=True)
        common = {'client_id': ['gfcode-client']}
        exchange = dict(common, grant_type=['authorization_code'], code=['one+&'],
                        redirect_uri=['http://127.0.0.1:7777/callback'], code_verifier=['verifier'])
        refresh = dict(common, grant_type=['refresh_token'], refresh_token=['refresh+&'])
        if self.path == '/api/v1/oauth2/token' and data in (exchange, refresh) and self.headers['Content-Type'] == 'application/x-www-form-urlencoded':
            self.send_response(200)
            self.end_headers()
            self.wfile.write(json.dumps(dict(access_token='access', refresh_token='refresh+&', expires_in=60)).encode())
        else:
            self.send_error(400)

    def log_message(self, *_):
        pass


with HTTPServer(('127.0.0.1', 0), TokenHandler) as server:
    print(server.server_port, flush=True)
    server.serve_forever()
