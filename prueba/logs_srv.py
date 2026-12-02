import http.server, json, time
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.headers.get('Authorization')!='Bearer SECRETO': self.send_response(401); self.end_headers(); return
        self.send_response(200); self.send_header('Content-Type','application/json'); self.end_headers()
        for p in ['[111 0ms] inbound/tun[tun-entrada]: inbound connection from 172.19.0.1:50001','[111 0ms] inbound/tun[tun-entrada]: inbound connection to 142.250.1.4:443','[111 2ms] router: sniffed protocol: tls, domain: www.google.com',
                  '[222 0ms] inbound/tun[tun-entrada]: inbound packet connection from 172.19.0.1:50002','[222 1ms] router: sniffed packet protocol: quic, domain: rr1.googlevideo.com, client: chromium',
                  '[333 0ms] inbound/tun[tun-entrada]: inbound packet connection from [fdfe:dcba:9876::1]:50003','[333 0ms] router: sniffed packet protocol: dns']:
            self.wfile.write((json.dumps({'type':'debug','payload':p})+'\n').encode()); self.wfile.flush(); time.sleep(0.05)
        time.sleep(1)
    def log_message(self,*a): pass
http.server.HTTPServer(('127.0.0.1',19191),H).serve_forever()
