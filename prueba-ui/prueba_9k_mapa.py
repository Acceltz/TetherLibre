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
    pg.click('.nav button[data-ir="analisis"]'); pg.wait_for_timeout(500)
    pg.click('#an-sub button[data-v="mapa"]'); pg.wait_for_timeout(700)
    print('primera vez:', pg.text_content('#mapa-nota'))
    pg.wait_for_timeout(2500)
    print('paises:', pg.text_content('#an-cuenta'), '| tabla:', pg.eval_on_selector_all('#mapa-tabla tr','t=>t.slice(0,5).map(r=>[...r.cells].map(c=>c.textContent).join(" | "))'))
    print('pintados:', pg.evaluate("[...document.querySelectorAll('#mapa path')].filter(p=>p.style.fill).length"), '| título CO:', pg.evaluate("document.querySelector('#mapa path[data-c=CO] title').textContent"))
    pg.screenshot(path='/tmp/9k-mapa.png', full_page=True)
    pg.select_option('#anf-app','NavegadorJuego.exe'); pg.wait_for_timeout(500)
    print('solo Overwolf:', pg.text_content('#an-cuenta'))
    pg.select_option('#anf-app','')
    pg.click('#mapa-dir button[data-v="entrantes"]'); pg.wait_for_timeout(1500)
    print('entrantes:', pg.eval_on_selector_all('#mapa-tabla tr','t=>t.map(r=>[...r.cells].map(c=>c.textContent).join(" | "))'), '| título:', pg.text_content('#mapa-titulo'))
    print('llamadas /api/geo:', estado_geo['n'])
    print('errores:', err)
    b.close()
