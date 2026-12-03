# Mapa sin el módulo mapa: /api/geo da 404 y la vista lo dice como las demás secciones, sin errores de página.
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9k_filtros.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
def manejar10(route, request):
    if urlparse(request.url).path=='/api/geo':
        return route.fulfill(status=404, body='{"error":"no existe"}', headers={'content-type':'application/json'})
    return manejar3(route, request)
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e)))
    pg.route('http://127.0.0.1:47800/**', manejar10)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1200)
    ir(pg,'analisis'); pg.wait_for_timeout(500)
    ir(pg,'analisis:mapa'); pg.wait_for_timeout(1500)
    nota=pg.text_content('#mapa-nota')
    print('nota del mapa:', 'OK' if 'no se cargó' in nota else 'FALLA', '|', nota)
    print('errores:', err)
    b.close()
