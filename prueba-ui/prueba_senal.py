import json
from playwright.sync_api import sync_playwright
fuente=open('prueba_cols.py',encoding='utf-8').read()
exec(fuente[:fuente.index('def manejar')])
estado['celular'].update({'senal':{'tipo':'LTE','rsrp':-90,'rsrq':-10,'sinr':10,'nivel':3},'anclaje':'Anclaje USB','wifi':False})
estado['ajustes']['quicTcp']=True
POST=[]
def manejar(route, request):
    from urllib.parse import urlparse
    p=urlparse(request.url).path
    if p in ('/','/app.js','/app.css') or p.startswith('/vistas/'):
        f={'/':'index.html','/app.js':'app.js','/app.css':'app.css'}.get(p, p[1:])
        ct={'/':'text/html; charset=utf-8','/app.js':'text/javascript; charset=utf-8','/app.css':'text/css; charset=utf-8'}.get(p, 'text/javascript; charset=utf-8')
        return route.fulfill(status=200, body=open(f'{UI}/{f}','rb').read(), headers={'content-type':ct,'content-security-policy':CSP})
    if request.method=='POST': POST.append(p+' '+(request.post_data or ''))
    if p in ('/api/apps','/api/servidores'): return route.fulfill(status=200, body=json.dumps({'lista':[],'cargando':0}), headers={'content-type':'application/json'})
    if p in RUTAS: return route.fulfill(status=200, body=json.dumps(RUTAS[p]), headers={'content-type':'application/json'})
    return route.fulfill(status=200, body='{"ok":true}', headers={'content-type':'application/json'})
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1320,'height':860})
    pg.on('pageerror', lambda e: err.append(str(e)))
    pg.route('http://127.0.0.1:47800/**', manejar)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1500)
    print('celular:', pg.eval_on_selector_all('#p-celular .dato', "ds=>ds.map(d=>d.textContent)"))
    pg.locator('#p-celular').screenshot(path='18-celular.png')
    pg.click('.nav button[data-ir="ajustes"]'); pg.wait_for_timeout(500)
    print('quic marcado:', pg.get_attribute('#aj-quic','aria-checked')); pg.click('#aj-quic'); pg.wait_for_timeout(500); print('POST:', POST)
    b.close()
print('errores:', err or 'ninguno')
