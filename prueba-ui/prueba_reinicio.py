import json
from playwright.sync_api import sync_playwright
fuente=open('prueba_cols.py',encoding='utf-8').read()
exec(fuente[:fuente.index('def manejar')])
ST={'caido':False,'pedidos':[]}
def manejar(route, request):
    from urllib.parse import urlparse
    u=urlparse(request.url); p=u.path
    if p in ('/','/app.js','/app.css') or p.startswith('/vistas/'):
        f={'/':'index.html','/app.js':'app.js','/app.css':'app.css'}.get(p, p[1:])
        ct={'/':'text/html; charset=utf-8','/app.js':'text/javascript; charset=utf-8','/app.css':'text/css; charset=utf-8'}.get(p, 'text/javascript; charset=utf-8')
        return route.fulfill(status=200, body=open(f'{UI}/{f}','rb').read(), headers={'content-type':ct,'content-security-policy':CSP})
    if ST['caido']: return route.abort()
    if request.method=='POST': ST['pedidos'].append(p)
    if p=='/api/actualizar': estado['confirmando']=True
    if p=='/api/reabrir': estado['reabrir']=False
    if p in ('/api/apps','/api/servidores'): return route.fulfill(status=200, body=json.dumps({'lista':[],'cargando':0}), headers={'content-type':'application/json'})
    if p in RUTAS: return route.fulfill(status=200, body=json.dumps(RUTAS[p]), headers={'content-type':'application/json'})
    return route.fulfill(status=200, body='{"ok":true}', headers={'content-type':'application/json'})
errores=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1320,'height':860})
    pg.on('pageerror', lambda e: errores.append('pageerror: '+str(e)))
    pg.on('console', lambda m: errores.append(m.type+': '+m.text) if m.type=='error' else None)
    pg.add_init_script("window.__msgs=[];window.__oy=[];window.chrome=window.chrome||{};window.chrome.webview={postMessage:(m)=>window.__msgs.push(m),addEventListener:(t,f)=>window.__oy.push(f)};")
    pg.route('http://127.0.0.1:47800/**', manejar)
    estado.update({'actualizacion':[{'archivo':'scripts\\servidor.ps1','bytes':130000,'t':'2026-12-02T00:40:00'}],'reabrir':False,'confirmando':False})
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1500)
    print('1 aviso:', pg.text_content('#actualiza-texto'), '| botón:', pg.text_content('#actualiza-btn'))
    pg.click('#actualiza-btn'); pg.wait_for_timeout(1300)
    print('2 tras Instalar:', pg.text_content('#actualiza-texto'), '| botón visible:', pg.is_visible('#actualiza-btn'))
    ST['caido']=True; pg.wait_for_timeout(2500)
    print('3 motor reiniciándose:', pg.text_content('#actualiza-texto'), '| aviso rojo visible:', pg.is_visible('#aviso'))
    estado.update({'actualizacion':[],'confirmando':False,'revision':'9b'}); ST['caido']=False; pg.wait_for_timeout(2000)
    print('4 motor de vuelta: banner oculto:', pg.is_hidden('#actualiza'), '| aviso oculto:', pg.is_hidden('#aviso'))
    # Ventana vieja: no anuncia que puede reabrirse
    estado['reabrir']=True; pg.wait_for_timeout(1300)
    print('5 ventana vieja:', pg.text_content('#actualiza-texto')[:80])
    # Ventana nueva: anuncia y el panel le pide reabrirse
    pg.evaluate("window.__oy.forEach(f=>f({data:'ventana:reabre'}))"); pg.wait_for_timeout(1500)
    print('6 ventana nueva:', pg.text_content('#actualiza-texto'), '| mensajes:', pg.evaluate('window.__msgs'), '| POST:', ST['pedidos'])
    # Cancelar en el cuadro: vuelve el botón Instalar
    estado.update({'actualizacion':[{'archivo':'ui\\app.js','bytes':1000,'t':'2026-12-02T00:41:00'}],'reabrir':False})
    pg.reload(); pg.wait_for_timeout(1500); pg.click('#actualiza-btn'); pg.wait_for_timeout(1200)
    estado['confirmando']=False; pg.wait_for_timeout(5500)
    print('7 tras responder No:', pg.text_content('#actualiza-texto')[:60], '| botón visible:', pg.is_visible('#actualiza-btn'))
    ST['caido']=True; pg.wait_for_timeout(2000); print('8 caída sin actualizar, aviso:', pg.text_content('#aviso-texto')[:40])
    b.close()
print('ERRORES:', errores or 'ninguno')
