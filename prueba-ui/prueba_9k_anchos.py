import json
from urllib.parse import urlparse, parse_qs
from playwright.sync_api import sync_playwright
fuente=open('prueba_9k_filtros.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
MED="""()=>[...document.querySelectorAll('.vista:not([hidden]) .tabla-caja')].filter(c=>c.offsetParent).map(c=>{const t=c.querySelector('table');if(!t)return null;
 const rows=[...t.tBodies[0].rows].filter(r=>r.cells.length>1);const hs=rows.map(r=>Math.round(r.getBoundingClientRect().height));
 return {id:t.tBodies[0].id,desborda:c.scrollWidth-c.clientWidth,fija:t.classList.contains('fija'),anchos:[...t.tHead.rows[0].cells].map(x=>Math.round(x.getBoundingClientRect().width)).join(','),alto:[Math.min(...hs),Math.max(...hs)]}}).filter(Boolean)"""
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.route('http://127.0.0.1:47800/**', manejar3)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1200)
    antes={}
    for v in ['apps','conexiones','servidores','juegos','exposicion','ajustes']:
        pg.click(f'.nav button[data-ir="{v}"]'); pg.wait_for_timeout(1300)
        for m in pg.evaluate(MED): antes[m['id']]=m['anchos']; print(v, m)
        pg.screenshot(path=f'/tmp/9k-{v}.png')
    pg.click('.nav button[data-ir="analisis"]'); pg.wait_for_timeout(600)
    for sub in ['protocolos','conversaciones','extremos','dns']:
        pg.click(f'#an-sub button[data-v="{sub}"]'); pg.wait_for_timeout(1300)
        for m in pg.evaluate(MED): antes[m['id']]=m['anchos']; print(sub, m)
    pg.screenshot(path='/tmp/9k-dns.png')
    pg.click('#an-sub button[data-v="conversaciones"]'); pg.wait_for_timeout(1300); pg.screenshot(path='/tmp/9k-conv2.png')
    # Datos nuevos con textos largos: los anchos no deben cambiar
    cons.append({"id":"z","app":"programa-con-un-nombre-larguisimo-de-verdad.exe","ruta":"C:\\\\Users\\\\x\\\\AppData\\\\Local\\\\Programs\\\\carpeta-muy-larga\\\\otra\\\\mas\\\\programa.exe","host":"servidor.de.un.nombre.muy.pero.muy.largo.subdominio.ejemplo.cloudfront.net","ip":"2001:db8:20fa:ce00:1b:5af9:f100:93a1","puerto":"443","red":"tcp","u":1,"d":1,"inicio":"2026-12-01T18:59:00"})
    apps.append({"app":"programa-con-un-nombre-larguisimo-de-verdad.exe","ruta":"C:\\\\Users\\\\x\\\\AppData\\\\Local\\\\Programs\\\\carpeta-muy-larga\\\\otra\\\\mas\\\\programa.exe","u":1,"d":2,"activas":1,"bloqueada":False})
    for v in ['apps','conexiones']:
        pg.click(f'.nav button[data-ir="{v}"]'); pg.wait_for_timeout(2500)
        for m in pg.evaluate(MED): print('tras datos largos', v, m['id'], 'iguales' if antes.get(m['id'])==m['anchos'] else 'CAMBIARON '+antes.get(m['id'],'')+' -> '+m['anchos'], 'desborda', m['desborda'], 'alto', m['alto'])
    pg.hover('#con-tabla tr:last-child td:nth-child(2)'); pg.wait_for_timeout(200)
    print('title servidor largo:', pg.get_attribute('#con-tabla tr:last-child td:nth-child(2)','title'))
    pg.set_viewport_size({'width':1100,'height':700}); pg.wait_for_timeout(800)
    for m in pg.evaluate(MED): print('1100px', m)
    pg.screenshot(path='/tmp/9k-con-1100.png')
    print('errores:', err)
    b.close()
