# API de sing-box simulada para el medidor de dos redes: el celular responde 45 ms, el Wi-Fi falla (504).
import http.server, json, socketserver
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        ok = self.headers.get('Authorization') == 'Bearer secreto'
        if ok and self.path.startswith('/proxies/celular-directo/delay'):
            b = json.dumps({'delay': 45}).encode(); self.send_response(200)
        else:
            b = b'{"message":"timeout"}'; self.send_response(504)
        self.send_header('Content-Type', 'application/json'); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
s = socketserver.TCPServer(('127.0.0.1', 0), H); print(s.server_address[1], flush=True); s.serve_forever()
