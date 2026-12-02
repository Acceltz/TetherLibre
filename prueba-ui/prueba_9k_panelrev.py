import json
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9k_filtros.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
POST=[]
def manejar7(route, request):
    p=urlparse(request.url).path
    if request.method=='POST' and p=='/api/seguridad':
        POST.append(p); SEG['estado']='revisando'
        return route.fulfill(status=200, body='{"ok":true}', headers={'content-type':'application/json'})
    return manejar3(route, request)
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.route('http://127.0.0.1:47800/**', manejar7)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(2000)
    print('panel:', pg.text_content('#p-rev-resumen'), '|', pg.eval_on_selector_all('#p-rev-datos .dato','d=>d.map(x=>x.textContent)'))
    pg.locator('#p-rev-resumen').locator('xpath=ancestor::div[contains(@class,"caja")]').screenshot(path='/tmp/9k-panelrev.png')
    pg.click('#p-rev-revisar'); pg.wait_for_timeout(3500)
    print('tras revisar:', POST, pg.text_content('#p-rev-resumen'), 'deshabilitado:', pg.is_disabled('#p-rev-revisar'))
    pg.click('#p-rev-ver'); pg.wait_for_timeout(1500)
    print('ver detalle →', pg.evaluate('document.querySelector(".vista:not([hidden])").dataset.vista'))
    print('errores:', err)
    b.close()
