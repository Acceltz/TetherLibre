# Servidor falso de speed.cloudflare.com para velocidad_t: /__down?bytes=N manda N bytes y /__up recibe el cuerpo.
import http.server, socketserver, sys, threading
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    def log_message(self, *a): pass
    malos = [0]
    def do_GET(self):
        n = int(self.path.split('bytes=')[1]) if 'bytes=' in self.path else 0
        # Como Cloudflare: sin User-Agent o con más de 100 MB, 403; y las dos primeras descargas fallan (se deben repetir).
        if not self.headers.get('User-Agent') or n > 100000000 or H.malos[0] < 2:
            H.malos[0] += 1; self.send_response(403); self.send_header('Content-Length', '0'); self.end_headers(); return
        self.send_response(200); self.send_header('Content-Length', str(n)); self.end_headers()
        b = b'\0' * 65536
        try:
            while n > 0:
                k = min(n, len(b)); self.wfile.write(b[:k]); n -= k
        except Exception: pass
    def do_POST(self):
        n = int(self.headers.get('Content-Length', 0)); r = 0
        while r < n: d = self.rfile.read(min(65536, n - r)); r += len(d) if d else n
        self.send_response(200); self.send_header('Content-Length', '2'); self.end_headers(); self.wfile.write(b'ok')
class S(socketserver.ThreadingMixIn, http.server.HTTPServer): daemon_threads = True
s = S(('0.0.0.0', 0), H); print(s.server_address[1], flush=True); s.serve_forever()
