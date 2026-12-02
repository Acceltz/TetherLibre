import json
from playwright.sync_api import sync_playwright
fuente=open('prueba_cols.py',encoding='utf-8').read()
exec(fuente[:fuente.index('def manejar')])
estado['celular'].update({'senal':{'tipo':'LTE','rsrp':-90,'rsrq':-10,'sinr':10,'nivel':3},'anclaje':'Anclaje USB','wifi':False})
estado['ajustes']['quicTcp']=True
estado['ajustes']['apagarAnclaje']=True
estado['ajustes']['torrentCel']=False
estado['celApps']={'activo':True,'t':'01:40','error':'','lista':[{'uid':2000,'app':'TetherLibre (datos del PC)','d':52428800,'u':10485760},{'uid':-5,'app':'Compartir datos (anclaje o punto de acceso)','d':3145728,'u':1048576},{'uid':10100,'app':'com.ejemplo.videos','d':524288,'u':0}]}
POST=[]
def manejar(route, request):
    from urllib.parse import urlparse
    p=urlparse(request.url).path
    if p in ('/','/app.js','/app.css'):
        f={'/':'index.html','/app.js':'app.js','/app.css':'app.css'}[p]
        ct={'/':'text/html; charset=utf-8','/app.js':'text/javascript; charset=utf-8','/app.css':'text/css; charset=utf-8'}[p]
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
    print('celapps:', pg.eval_on_selector_all('#p-celapps-lista .dato', "ds=>ds.map(d=>d.textContent)"), pg.text_content('#p-celapps-t'))
    pg.locator('#p-celular').locator('..').screenshot(path='/tmp/19-celapps.png')
    pg.click('.nav button[data-ir="ajustes"]'); pg.wait_for_timeout(500)
    print('anclaje:', pg.get_attribute('#aj-anclaje','aria-checked'), 'torrent:', pg.get_attribute('#aj-torrent','aria-checked'))
    pg.click('#aj-anclaje'); pg.wait_for_timeout(300); pg.click('#aj-torrent'); pg.wait_for_timeout(400); print('POST:', POST)
    pg.locator('#aj-torrent').locator('xpath=ancestor::div[contains(@class,"caja")]').screenshot(path='/tmp/20-ajustes.png')
    print('errores:', err)
    b.close()
print('errores:', err or 'ninguno')
