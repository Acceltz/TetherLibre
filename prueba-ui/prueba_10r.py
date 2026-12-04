# 10r: Aplicaciones › Acciones: red elegida por programa (etiqueta, marca de la elegida y acción red-app).
import json
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9i.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
c=open('prueba_cols.py',encoding='utf-8').read(); exec(c[c.index('GRUPO={'):c.index('def manejar(route, request):')])
LISTA=[{'app':'chrome.exe','ruta':'C:\\Program Files\\Google\\Chrome\\chrome.exe','u':1e7,'d':3e8,'activas':4,'bloqueada':False,'cel':0,'limite':None,'limitada':False,'red':'wifi'},
       {'app':'Discord.exe','ruta':'','u':1e6,'d':2e7,'activas':1,'bloqueada':False,'cel':0,'limite':None,'limitada':False,'red':''},
       {'app':'svchost.exe','ruta':'','u':1e5,'d':2e6,'activas':1,'bloqueada':False,'cel':0,'limite':None,'limitada':False,'red':''}]
CUANDO=['ya']
POST=[]
def manejar10r(route, request):
    p=urlparse(request.url).path
    if p=='/api/apps': return route.fulfill(status=200, body=json.dumps({'lista':LISTA,'cargando':0}), headers={'content-type':'application/json'})
    if request.method=='POST' and p=='/api/accion':
        POST.append(json.loads(request.post_data or '{}'))
        return route.fulfill(status=200, body=json.dumps({'ok':True,'cuando':CUANDO[0]}), headers={'content-type':'application/json'})
    return manejar2(route, request)
ok=lambda c: 'OK' if c else 'FALLA'
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':900})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.add_init_script("window.__msgs=[];window.chrome=window.chrome||{};window.chrome.webview={postMessage:(m)=>window.__msgs.push(m)};")
    pg.route('http://127.0.0.1:47800/**', manejar10r)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1800)
    ir(pg,'apps'); pg.wait_for_timeout(1200)
    fila_c=pg.locator('#apps-tabla tr', has_text='chrome.exe'); fila_d=pg.locator('#apps-tabla tr', has_text='Discord.exe')
    print('etiqueta «por Wi-Fi» en el programa con red elegida:', ok(fila_c.locator('.etq', has_text='por Wi-Fi').count()==1))
    print('sin etiqueta en el que no tiene:', ok(fila_d.locator('.etq').count()==0))
    fila_c.locator('button', has_text='Acciones').click(); pg.wait_for_timeout(300)
    items=[x.strip() for x in pg.locator('.menu .menu-it').all_inner_texts()]
    print('el menú trae las tres opciones de red:', ok(all(any(t.endswith(s) for t in items) for s in ['Red: la que elija TetherLibre','Red: siempre los datos del celular','Red: siempre el Wi-Fi o cable'])), [t for t in items if 'Red:' in t])
    print('marca la elegida (Wi-Fi):', ok('✓ Red: siempre el Wi-Fi o cable' in items and 'Red: la que elija TetherLibre' in items and '✓ Red: la que elija TetherLibre' not in items))
    pg.locator('.menu .menu-it', has_text='Red: siempre los datos del celular').click(); pg.wait_for_timeout(800)
    print('pide la red del celular para chrome.exe:', ok(POST and POST[-1]=={'accion':'red-app','app':'chrome.exe','red':'celular'}), POST[-1:] )
    msg=pg.evaluate("Array.from(document.querySelectorAll('.aviso, #aviso, [role=status]')).map(x=>x.textContent).join(' | ')")
    print('avisa en lenguaje claro:', ok('irá siempre por los datos del celular' in msg and 'se reinicia' in msg), msg[:200])
    fila_d.locator('button', has_text='Acciones').click(); pg.wait_for_timeout(300)
    items=[x.strip() for x in pg.locator('.menu .menu-it').all_inner_texts()]
    print('sin red elegida marca «la que elija TetherLibre»:', ok('✓ Red: la que elija TetherLibre' in items))
    pg.keyboard.press('Escape'); pg.wait_for_timeout(200)
    CUANDO[0]=''; pg.locator('.menu .menu-it', has_text='Red: la que elija TetherLibre').click() if pg.locator('.menu .menu-it', has_text='Red: la que elija TetherLibre').count() else (fila_d.locator('button', has_text='Acciones').click(), pg.wait_for_timeout(300), pg.locator('.menu .menu-it', has_text='Red: la que elija TetherLibre').click())
    pg.wait_for_timeout(800)
    msg=pg.evaluate("Array.from(document.querySelectorAll('.aviso, #aviso, [role=status]')).map(x=>x.textContent).join(' | ')")
    print('si ya estaba así, lo dice y no reinicia:', ok('ya estaba así' in msg and 'se reinicia' not in msg), msg[:160])
    pg.locator('#apps-tabla tr', has_text='svchost.exe').locator('button', has_text='Acciones').click(); pg.wait_for_timeout(300)
    items=[x.strip() for x in pg.locator('.menu .menu-it').all_inner_texts()]
    print('un programa protegido no ofrece elegir red:', ok(items and not any('Red:' in x for x in items)), items[:4])
    pg.screenshot(path='/tmp/p10r.png')
    b.close()
print('errores de página:', err if err else 'ninguno')
