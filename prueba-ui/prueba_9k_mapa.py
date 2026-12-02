import json, gzip, ipaddress
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9k_filtros.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
# Base de prueba con el formato de DB-IP (ip_start,ip_end,country): un país por cada primer octeto y algunos bloques IPv6.
P=['US','CO','BR','DE','FR','NL','JP','GB','ES','MX','CL','AR','CA','SG']
filas=['0.0.0.0,0.255.255.255,ZZ']+['%d.0.0.0,%d.255.255.255,%s'%(o,o,P[o%len(P)]) for o in range(1,224)]+['10.0.0.0,10.255.255.255,ZZ'] 
filas=[f for f in filas if not f.startswith('10.0.0.0,10.255')]+[]
filas=sorted(set(filas), key=lambda f: int(ipaddress.ip_address(f.split(',')[0])))
filas+=['2600::,26ff:ffff:ffff:ffff:ffff:ffff:ffff:ffff,US','2800::,28ff:ffff:ffff:ffff:ffff:ffff:ffff:ffff,CO','2a00::,2aff:ffff:ffff:ffff:ffff:ffff:ffff:ffff,DE']
GEO=gzip.compress(('\n'.join(filas)+'\n').encode())
estado_geo={'n':0}
EXP['entrantes']=[{'desde':'203.0.113.13:51000','puerto':3389,'programa':'svchost'},{'desde':'[2a00:1450::5]:443','puerto':445,'programa':'Sistema'}]
def manejar5(route, request):
    p=urlparse(request.url).path
    if p=='/api/geo':
        estado_geo['n']+=1
        if estado_geo['n']==1: return route.fulfill(status=202, body=json.dumps({'estado':'bajando','error':''}), headers={'content-type':'application/json'})
        return route.fulfill(status=200, body=GEO, headers={'content-type':'application/octet-stream'})
    return manejar3(route, request)
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.route('http://127.0.0.1:47800/**', manejar5)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1200)
    ir(pg,'analisis'); pg.wait_for_timeout(500)
    ir(pg,'analisis:mapa'); pg.wait_for_timeout(700)
    print('primera vez:', pg.text_content('#mapa-nota'))
    pg.wait_for_timeout(2500)
    print('paises:', pg.text_content('#an-cuenta'), '| tabla:', pg.eval_on_selector_all('#mapa-tabla tr','t=>t.slice(0,5).map(r=>[...r.cells].map(c=>c.textContent).join(" | "))'))
    print('pintados:', pg.evaluate("[...document.querySelectorAll('#mapa path')].filter(p=>p.style.fill).length"))
    # Ficha: aparece al pasar el mouse, queda fija con clic, se cierra con Escape / ×
    bx=pg.locator('#mapa path[data-c="US"]').bounding_box(); pg.mouse.move(bx['x']+bx['width']*0.5, bx['y']+bx['height']*0.6); pg.wait_for_timeout(200)
    print('hover US visible:', pg.is_visible('#mapa-ficha'), '|', pg.text_content('#mapa-ficha')[:160])
    pg.mouse.move(5,5); pg.wait_for_timeout(200); print('al salir oculta:', not pg.is_visible('#mapa-ficha'))
    pg.mouse.click(bx['x']+bx['width']*0.5, bx['y']+bx['height']*0.6); pg.wait_for_timeout(200)
    pg.mouse.move(5,300); pg.wait_for_timeout(200); print('fija tras clic:', pg.is_visible('#mapa-ficha'), '| botón ×:', pg.locator('#mapa-ficha .aviso-cerrar').count())
    pg.screenshot(path='/tmp/9m-ficha.png')
    pg.keyboard.press('Escape'); pg.wait_for_timeout(150); print('Escape cierra:', not pg.is_visible('#mapa-ficha'))
    pg.mouse.click(bx['x']+bx['width']*0.5, bx['y']+bx['height']*0.6); pg.wait_for_timeout(150); pg.click('#mapa-ficha .aviso-cerrar'); pg.wait_for_timeout(150); print('× cierra:', not pg.is_visible('#mapa-ficha'))
    pg.screenshot(path='/tmp/9k-mapa.png', full_page=True)
    pg.select_option('#anf-app','NavegadorJuego.exe'); pg.wait_for_timeout(500)
    print('solo Overwolf:', pg.text_content('#an-cuenta'))
    pg.select_option('#anf-app','')
    pg.click('#mapa-dir button[data-v="entrantes"]'); pg.wait_for_timeout(1500)
    print('entrantes:', pg.eval_on_selector_all('#mapa-tabla tr','t=>t.map(r=>[...r.cells].map(c=>c.textContent).join(" | "))'), '| título:', pg.text_content('#mapa-titulo'))
    bx=pg.locator('#mapa path[data-c="ES"]').bounding_box(); pg.mouse.click(bx['x']+bx['width']*0.4, bx['y']+bx['height']*0.5); pg.wait_for_timeout(200)
    print('ficha entrante ES:', pg.text_content('#mapa-ficha')); pg.screenshot(path='/tmp/9m-ficha-ent.png')
    print('llamadas /api/geo:', estado_geo['n'])
    print('errores:', err)
    b.close()
