import json
from urllib.parse import urlparse, parse_qs
from playwright.sync_api import sync_playwright
fuente=open('prueba_9h.py',encoding='utf-8').read()
exec(fuente[:fuente.index('err=[]')])
estado['alertas']=[{'id':1,'t':'2026-12-02T02:00:00','msg':'vieja'}]
estado['limite']={'dia':850.0,'mes':3100.0,'desde':'2026-12-01','topeDia':1024.0,'topeMes':10240.0,'accion':'avisar'}
estado['ajustes'].update({'limiteCel':{'dia':1024,'mes':10240,'corte':1,'accion':'avisar'},'alertaNueva':True,'limitesApp':{'qbittorrent.exe':500}})
for a in apps: a['cel']=12e6
REGLAS={'firewall':[{'id':'TetherLibre-0123456789ab','nombre':'TetherLibre · bloquear raro.exe (todas las redes)','direccion':'salida','activa':True}],'dominios':['ads.example.com'],'tunel':['OneDrive.exe'],'porLimite':[],'limitesApp':{'qbittorrent.exe':500}}
POST=[]
def manejar2(route, request):
    p=urlparse(request.url).path
    if request.method=='POST' and p in ('/api/accion','/api/ajustes','/api/bloquear'):
        POST.append(p+' '+(request.post_data or '')); body={'ok':True}
        if '"huella"' in (request.post_data or ''): body={'ok':True,'sha256':'ab'*32}
        return route.fulfill(status=200, body=json.dumps(body), headers={'content-type':'application/json'})
    if p=='/api/reglas': return route.fulfill(status=200, body=json.dumps(REGLAS), headers={'content-type':'application/json'})
    return manejar(route, request)
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    ctx=b.new_context(viewport={'width':1400,'height':900}, accept_downloads=True); pg=ctx.new_page()
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.add_init_script("window.__msgs=[];window.chrome=window.chrome||{};window.chrome.webview={postMessage:(m)=>window.__msgs.push(m)};")
    pg.route('http://127.0.0.1:47800/**', manejar2)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1500)
    print('panel celular:', pg.eval_on_selector_all('#p-celular .dato','d=>d.map(x=>x.textContent)')[-2:])
    estado['alertas'].append({'id':2,'t':'2026-12-02T03:00:00','msg':'Primera vez que Spotify.exe usa internet.','ir':'apps?buscar=Spotify.exe'}); pg.wait_for_timeout(1500)
    print('aviso:', pg.text_content('#aviso-texto'), '| ventana:', pg.evaluate('window.__msgs.filter(m=>m.startsWith("notificar"))'))
    pg.click('#aviso-ver'); pg.wait_for_timeout(1000)
    print('navega a:', pg.evaluate('document.querySelector(".vista:not([hidden])").dataset.vista'), '| buscar:', pg.input_value('#apps-buscar'), '| filas:', pg.eval_on_selector_all('#apps-tabla tr td:first-child','x=>x.map(e=>e.textContent.slice(0,12))'))
    pg.fill('#apps-buscar','')
    pg.click('.nav button[data-ir="apps"]'); pg.wait_for_timeout(1000)
    pg.click('#apps-tabla tr:first-child button:has-text("Acciones")'); pg.wait_for_timeout(300)
    print('menu app:', pg.eval_on_selector_all('.menu .menu-it, .menu .menu-campo span','x=>x.map(e=>e.textContent)'))
    pg.screenshot(path='/tmp/9i-menu-app.png')
    it=pg.locator('.menu .menu-it').nth(1); it.click(); pg.wait_for_timeout(200); print('confirmar:', it.text_content()); it.click(); pg.wait_for_timeout(600)
    pg.click('#apps-tabla tr:first-child button:has-text("Acciones")'); pg.wait_for_timeout(300)
    pg.fill('.menu-campo input','300'); pg.click('.menu-campo button'); pg.wait_for_timeout(600)
    pg.click('#apps-tabla tr:first-child button:has-text("Acciones")'); pg.wait_for_timeout(300)
    pg.locator('.menu .menu-it', has_text='VirusTotal').click(); pg.wait_for_timeout(600)
    print('ventana abrir:', pg.evaluate('window.__msgs.filter(m=>m.startsWith("abrir"))'))
    with pg.expect_download() as d: pg.click('#apps-exportar')
    f=d.value; print('csv:', f.suggested_filename, open(f.path(),encoding='utf-8-sig').read().splitlines()[:2])
    pg.click('.nav button[data-ir="servidores"]'); pg.wait_for_timeout(1200)
    pg.click('#srv-tabla tr:first-child button:has-text("Acciones")'); pg.wait_for_timeout(300)
    print('menu srv:', pg.eval_on_selector_all('.menu .menu-it','x=>x.map(e=>e.textContent)'))
    pg.locator('.menu .menu-it', has_text='y sus subdominios').click(); pg.wait_for_timeout(500)
    pg.keyboard.press('Escape')
    pg.click('.nav button[data-ir="exposicion"]'); pg.wait_for_timeout(1200)
    pg.click('#x-abiertos tr:nth-child(2) button:has-text("Acciones")'); pg.wait_for_timeout(300)
    print('menu puerto:', pg.eval_on_selector_all('.menu .menu-it','x=>x.map(e=>e.textContent)'))
    pg.keyboard.press('Escape')
    pg.click('.nav button[data-ir="ajustes"]'); pg.wait_for_timeout(1200)
    print('reglas:', pg.eval_on_selector_all('#aj-reglas tr td:first-child','x=>x.map(e=>e.textContent)'), '| limapps:', pg.eval_on_selector_all('#aj-limapps tr','x=>x.map(e=>e.textContent)'))
    print('lim campos:', pg.input_value('#lim-dia'), pg.input_value('#lim-mes'))
    pg.fill('#lim-dia','2'); pg.click('#lim-guardar'); pg.wait_for_timeout(500)
    pg.fill('#dom-nuevo','tracker.example.org'); pg.click('#dom-agregar'); pg.wait_for_timeout(500)
    pg.locator('#aj-reglas').locator('..').locator('..').screenshot(path='/tmp/9i-reglas.png')
    pg.locator('#lim-dia').locator('xpath=ancestor::div[contains(@class,"caja")]').screenshot(path='/tmp/9i-limites.png')
    print('POST:'); [print('  ',x) for x in POST]
    print('errores:', err)
    b.close()
