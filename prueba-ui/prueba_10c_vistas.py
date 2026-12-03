# Panel 10c: la vista Exposición vive en ui/vistas/exposicion.js y se registra sola en Seguridad; si su archivo no carga,
# Seguridad sigue funcionando con Reglas y Registro. La versión muestra la revisión del motor y los módulos.
import json
from playwright.sync_api import sync_playwright
UI = '/home/claude/kit/TetherLibre/ui'
CSP = "default-src 'none'; script-src 'self'; style-src 'self'; font-src data:; img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"
estado = {"fase": "detenido", "mensaje": "Datos del celular apagados", "quiere": False, "celular": {}, "velocidad": {"u": 0, "d": 0}, "serieU": [], "serieD": [],
          "sesion": {"u": 0, "d": 0}, "celSesion": {"u": 0, "d": 0}, "hoy": {"u": 0, "d": 0}, "conexiones": 0, "ajustes": {}, "version": "1.14.7", "versionApp": "2026.12.02.2", "revision": "10c", "ui": "a" * 32,
          "actualizacion": [], "modulos": [{"nombre": "exposicion", "error": ""}],
          "seguridad": {"carpeta": "blindada", "integridad": "verificada", "rechazos": 0, "bloqueada": False, "ultimo": "", "canal": "", "api": ""}}
expuesto = {"abiertos": [{"proto": "TCP", "dir": "todas las redes", "puerto": 445, "programa": "Sistema", "que": "SMB", "nivel": "revisar", "accion": "x"},
                         {"proto": "UDP", "dir": "0.0.0.0", "puerto": 5353, "programa": "chrome", "que": "", "nivel": "normal", "accion": ""}],
            "entrantes": [], "cortafuegos": [{"perfil": "Public", "activo": True}], "tunel": False, "salida": [{"programa": "chrome", "n": 3}], "salidaTotal": 3, "rango": "49152-65535"}
def correr(sin_vista):
    errores, pedidas = [], []
    def manejar(route, request):
        from urllib.parse import urlparse
        p = urlparse(request.url).path; pedidas.append(p)
        if p in ('/', '/app.js', '/app.css') or p.startswith('/vistas/'):
            if sin_vista and p.startswith('/vistas/'): return route.fulfill(status=404, body='{}', headers={'content-type': 'application/json'})
            f = {'/': 'index.html', '/app.js': 'app.js', '/app.css': 'app.css'}.get(p, p[1:])
            ct = {'/': 'text/html; charset=utf-8', '/app.css': 'text/css; charset=utf-8'}.get(p, 'text/javascript; charset=utf-8')
            return route.fulfill(status=200, body=open(f'{UI}/{f}', 'rb').read(), headers={'content-type': ct, 'content-security-policy': CSP})
        datos = {'/api/estado': estado, '/api/expuesto': expuesto, '/api/seguridad': {}}.get(p)
        if datos is not None: return route.fulfill(status=200, body=json.dumps(datos), headers={'content-type': 'application/json'})
        return route.fulfill(status=200, body='{}' if p.endswith(('ajustes', 'prioridad')) else '[]', headers={'content-type': 'application/json'})
    with sync_playwright() as pw:
        b = pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
        pg = b.new_page(viewport={'width': 1320, 'height': 860})
        pg.on('pageerror', lambda e: errores.append('pageerror: ' + str(e)))
        pg.on('console', lambda m: errores.append('consola: ' + m.text) if m.type == 'error' and 'Failed to load resource' not in m.text else None)
        pg.route('http://127.0.0.1:47800/**', manejar)
        pg.goto('http://127.0.0.1:47800/#t=' + 'A' * 43)
        pg.wait_for_timeout(2000)
        pg.click('.nav button[data-ir="seguridad"]'); pg.wait_for_timeout(1500)
        pest = pg.eval_on_selector_all('#subnav button', 'bs => bs.map(b => b.dataset.v + "=" + b.textContent)')
        visible = pg.eval_on_selector_all('section.vista', 'ss => ss.filter(s => !s.hidden).map(s => s.dataset.vista)')
        filas = pg.eval_on_selector_all('#x-abiertos tr', 'ts => ts.length')
        version = pg.inner_text('#mini-version'); titulo = pg.get_attribute('#mini-version', 'title')
        pg.evaluate("document.querySelector('.nav button[data-ir=\"panel\"]').click()"); pg.wait_for_timeout(800)
        pg.click('#p-rev-ver'); pg.wait_for_timeout(1200)
        tras_ver = pg.eval_on_selector_all('section.vista', 'ss => ss.filter(s => !s.hidden).map(s => s.dataset.vista)')
        aviso_txt = pg.inner_text('#aviso') if pg.query_selector('#aviso') else ''
        b.close()
    return pest, visible, filas, version, titulo, errores, pedidas, tras_ver, aviso_txt
pest, visible, filas, version, titulo, errores, pedidas, tras_ver, aviso_txt = correr(False)
print('con vista:', 'OK' if pest[:1] == ['exposicion=Exposición y revisión'] and visible == ['exposicion'] and filas == 2 and not errores else 'FALLA', '|', pest, visible, filas, errores)
print('versión y módulos:', 'OK' if version.startswith('versión 2026.12.02.2 (10c) · sing-box 1.14.7') and titulo == 'Módulos del motor: exposicion' else 'FALLA', '|', version, '|', titulo)
print('Ver revisión desde el Panel lleva a Exposición:', 'OK' if tras_ver == ['exposicion'] else 'FALLA', tras_ver)
print('pidió la vista y su API:', 'OK' if '/vistas/exposicion.js' in pedidas and '/api/expuesto' in pedidas else 'FALLA')
pest, visible, filas, version, titulo, errores, pedidas, tras_ver, aviso_txt = correr(True)
print('sin la vista:', 'OK' if [x.split('=')[0] for x in pest] == ['reglas', 'registro'] and visible == ['reglas'] and not errores else 'FALLA', '|', pest, visible, errores)
print('sin la vista, Ver revisión avisa:', 'OK' if 'no se cargó' in aviso_txt and tras_ver == ['panel'] else 'FALLA', '|', aviso_txt, tras_ver)
