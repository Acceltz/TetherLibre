# 10s: la gráfica del Panel sin medición lo dice (y por qué), en vez de quedarse vacía o con datos viejos.
import json
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
exec(open('prueba_cols.py',encoding='utf-8').read().split('errores=[]')[0])
c=open('prueba_cols.py',encoding='utf-8').read(); exec(c[c.index('GRUPO={'):c.index('def manejar(route, request):')])
exec(c[c.index('def manejar(route, request):'):c.index('\n', c.index('return route.fulfill(status=401'))+1].replace('def manejar(','def manejar0('))
ok=lambda x: 'OK' if x else 'FALLA'
def caso(est, espera):
    err=[]
    def man(route, request):
        p=urlparse(request.url).path
        if p=='/api/estado': return route.fulfill(status=200, body=json.dumps(est), headers={'content-type':'application/json'})
        r=manejar0(route, request)
        if r is not None or p in ('/','/app.js','/app.css') or p.startswith('/vistas/'): return r
        b=RUTAS.get(p, {}); return route.fulfill(status=200, body=json.dumps(b), headers={'content-type':'application/json'})
    with sync_playwright() as pw:
        b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
        pg=b.new_page(viewport={'width':1366,'height':900})
        pg.on('pageerror', lambda e: err.append(str(e)))
        pg.add_init_script("window.__txt=[];const f=CanvasRenderingContext2D.prototype.fillText;CanvasRenderingContext2D.prototype.fillText=function(t,...a){window.__txt.push(String(t));return f.call(this,t,...a)};")
        pg.route('http://127.0.0.1:47800/**', man)
        pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(2500)
        txt=pg.evaluate('window.__txt'); b.close()
    return [t for t in txt if 'medición' in t or 'contadores' in t], err
e1=dict(estado); e1.update({'serieD':[],'serieU':[],'fase':'detenido','modo':None,'adaptador':'Windows no deja crear el adaptador de TetherLibre: … Reinicia Windows'})
t1,er1=caso(e1, 0)
print('sin datos y con el aviso del adaptador, la gráfica lo dice:', ok(any('Windows no deja abrir el adaptador' in t for t in t1)), t1[:1])
e2=dict(estado); e2.update({'serieD':[],'serieU':[],'adaptador':''})
t2,er2=caso(e2, 0)
print('sin datos y sin aviso: «Sin medición en este momento»:', ok(any(t=='Sin medición en este momento' for t in t2)), t2[:1])
t3,er3=caso(dict(estado), 0)
print('con datos no sale el texto:', ok(not t3), t3[:1])
e4=dict(estado); e4.update({'medicion':'contadores','modo':None,'fase':'detenido','adaptador':'Windows no deja…'})
t4,er4=caso(e4, 0)
print('midiendo sin túnel, la gráfica dice que es el total de la red:', ok(any('contadores de Windows' in t for t in t4) and not any('Sin medición' in t for t in t4)), t4[:1])
print('errores de página:', (er1+er2+er3+er4) or 'ninguno')
