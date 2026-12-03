# Panel 10a: aviso de actualización incompleta (sin botón) y lista para instalar (con botón).
import json
from playwright.sync_api import sync_playwright
UI = '/home/claude/kit/TetherLibre/ui'
CSP = "default-src 'none'; script-src 'self'; style-src 'self'; font-src data:; img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"
estado = {"fase": "detenido", "mensaje": "Datos del celular apagados", "quiere": False, "celular": {}, "velocidad": {"u": 0, "d": 0}, "serieU": [], "serieD": [],
          "sesion": {"u": 0, "d": 0}, "hoy": {"u": 0, "d": 0}, "conexiones": 0, "ajustes": {}, "version": "1.14.7", "revision": "10a", "ui": "a" * 32,
          "actualizacion": [], "actualizacionError": "falta ui\\vistas\\redes.js en la carpeta «actualizacion».",
          "seguridad": {"carpeta": "blindada", "integridad": "verificada", "rechazos": 0, "bloqueada": False, "ultimo": "", "canal": "", "api": ""}}
errores = []
def manejar(route, request):
    from urllib.parse import urlparse
    p = urlparse(request.url).path
    if p in ('/', '/app.js', '/app.css') or p.startswith('/vistas/'):
        f = {'/': 'index.html', '/app.js': 'app.js', '/app.css': 'app.css'}.get(p, p[1:])
        ct = {'/': 'text/html; charset=utf-8', '/app.js': 'text/javascript; charset=utf-8', '/app.css': 'text/css; charset=utf-8'}.get(p, 'text/javascript; charset=utf-8')
        return route.fulfill(status=200, body=open(f'{UI}/{f}', 'rb').read(), headers={'content-type': ct, 'content-security-policy': CSP})
    if p == '/api/estado':
        return route.fulfill(status=200, body=json.dumps(estado), headers={'content-type': 'application/json'})
    return route.fulfill(status=200, body='{}' if p.endswith(('ajustes', 'expuesto', 'prioridad')) else '[]', headers={'content-type': 'application/json'})
with sync_playwright() as pw:
    b = pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg = b.new_page(viewport={'width': 1320, 'height': 860})
    pg.on('pageerror', lambda e: errores.append('pageerror: ' + str(e)))
    pg.route('http://127.0.0.1:47800/**', manejar)
    pg.goto('http://127.0.0.1:47800/#t=' + 'A' * 43)
    pg.wait_for_timeout(2500)
    vis = pg.is_visible('#actualiza'); txt = pg.inner_text('#actualiza-texto'); btn = pg.is_visible('#actualiza-btn')
    print('incompleta:', 'OK' if vis and 'todavía no se puede instalar: falta ui\\vistas\\redes.js' in txt and not btn else 'FALLA', '|', txt, '| botón', btn)
    estado['actualizacionError'] = ''
    estado['actualizacion'] = [{"archivo": "ui\\vistas\\juegos.js", "bytes": 2048, "t": "2026-12-03T01:00:00", "md5": "b" * 32}, {"archivo": "manifiesto.json", "bytes": 300, "t": "2026-12-03T01:00:00", "md5": "c" * 32}]
    pg.wait_for_timeout(4500)
    txt = pg.inner_text('#actualiza-texto'); btn = pg.is_visible('#actualiza-btn') and pg.inner_text('#actualiza-btn') == 'Instalar'
    print('lista:', 'OK' if 'ui\\vistas\\juegos.js, manifiesto.json' in txt and btn else 'FALLA', '|', txt)
    estado['actualizacion'] = []
    pg.wait_for_timeout(4500)
    print('sin nada:', 'OK' if not pg.is_visible('#actualiza') else 'FALLA')
    b.close()
print('ERRORES:', errores or 'ninguno')
