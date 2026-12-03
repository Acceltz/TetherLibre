# Modo juego sin el módulo juegos: /api/juegos da 404 y la vista igual se pinta.
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9l_nav.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
def manejar9(route, request):
    if urlparse(request.url).path.startswith('/api/juegos'):
        return route.fulfill(status=404, content_type='application/json', body='{"error":"no existe"}')
    return manejar3(route, request)
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e)))
    pg.add_init_script("window.chrome=window.chrome||{};window.chrome.webview={postMessage:(m)=>0};")
    pg.route('http://127.0.0.1:47800/**', manejar9)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1500)
    pg.click('#btn-juego'); pg.wait_for_timeout(2500)
    print('estado:', pg.eval_on_selector_all('#jg-estado .dato','d=>d.map(x=>x.innerText.replace(/\\n/g,": "))'))
    print('avisos:', pg.eval_on_selector_all('.aviso, #avisos *','d=>d.map(x=>x.innerText).filter(t=>/No se pudo cargar/.test(t))'))
    print('errores:', err)
    b.close()
