import json
from playwright.sync_api import sync_playwright
fuente=open('prueba_9k_filtros.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
refs=juegos['referencias']
refs[0]['anterior']={'t':'2026-01-01T12:00:00','m':61.2,'mn':57.0,'j':2.1,'p':0,'d':'celular','s':'104.160.159.251'}
refs[0]['historial']=[63.1,60.0,61.2,-1,70.5,61.2]
refs[4]['anterior']={'t':'2026-12-02T09:05:00','m':None,'mn':None,'j':None,'p':100,'d':'PC','s':''}
refs[4]['historial']=[-1]
juegos['propios']=[{'id':'propio-servidor.ejemplo.com','juego':'Otro servidor','region':'','host':'servidor.ejemplo.com','resultado':None,'anterior':{'t':'2026-11-30T18:00:00','m':145.0,'mn':140,'j':9.0,'p':0,'d':'PC','s':'servidor.ejemplo.com'},'historial':[150,145]}]
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.route('http://127.0.0.1:47800/**', manejar3)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1200)
    pg.click('.nav button[data-ir="juegos"]'); pg.wait_for_timeout(1500)
    print('lol filas:', pg.eval_on_selector_all('#j-lol tr','t=>t.map(r=>[...r.cells].slice(10,12).map(c=>c.textContent+(c.title?" ["+c.title+"]":"")).join(" | "))'))
    print('propios:', pg.eval_on_selector_all('#j-propios tr','t=>t.map(r=>[...r.cells].map(c=>c.textContent).join(" | "))'))
    print('desborda:', pg.evaluate("[...document.querySelectorAll('.vista:not([hidden]) .tabla-caja')].map(c=>c.scrollWidth-c.clientWidth)"))
    pg.screenshot(path='/tmp/9k-juegos.png', full_page=True)
    print('errores:', err)
    b.close()
