import json
from playwright.sync_api import sync_playwright
fuente=open('prueba_9k_filtros.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
base=list(srv)
for i in range(300): srv.append(dict(base[i%len(base)], host='h%03d.ejemplo.com'%i))
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.route('http://127.0.0.1:47800/**', manejar3)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1200)
    # 5) restablecer por tabla
    pg.click('.nav button[data-ir="apps"]'); pg.wait_for_timeout(1000)
    pg.click('#apps-tabla >> xpath=ancestor::table//th[3]')  # ordenar por Descarga
    pg.click('.nav button[data-ir="servidores"]'); pg.wait_for_timeout(1500)
    pg.click('#srv-tabla >> xpath=ancestor::table//th[7]'); pg.wait_for_timeout(200)
    print('guardadas antes:', pg.evaluate("Object.keys(JSON.parse(localStorage.getItem('tl-columnas')))"))
    pg.click('#srv-tabla >> xpath=ancestor::table//th[2]', button='right'); pg.wait_for_timeout(300)
    print('menu:', pg.eval_on_selector_all('.menu .menu-it','x=>x.map(e=>e.textContent)'))
    pg.locator('.menu .menu-it').first.click(); pg.wait_for_timeout(300)
    print('guardadas después:', pg.evaluate("JSON.parse(localStorage.getItem('tl-columnas'))"))
    # 7) botones de inicio/fin
    print('saltos visibles:', pg.is_visible('#saltos'), '| arriba deshabilitado:', pg.is_disabled('#ir-arriba'))
    pg.click('#ir-abajo'); pg.wait_for_timeout(1200); print('tras ↓ scrollY:', pg.evaluate('scrollY'), '| abajo deshabilitado:', pg.is_disabled('#ir-abajo'))
    pg.screenshot(path='/tmp/9k-saltos.png')
    pg.click('#ir-arriba'); pg.wait_for_timeout(1200); print('tras ↑ scrollY:', pg.evaluate('scrollY'))
    # 7) barra superior: ventana angosta para que la tabla no quepa
    pg.set_viewport_size({'width':760,'height':700}); pg.wait_for_timeout(800)
    sup=pg.evaluate("(()=>{const c=document.querySelector('#srv-tabla').closest('.tabla-caja'), s=c.previousElementSibling; return {visible:!s.hidden, ancho:s.firstChild.style.width, caja:c.scrollWidth}})()")
    print('barra superior:', sup)
    pg.evaluate("document.querySelector('#srv-tabla').closest('.tabla-caja').previousElementSibling.scrollLeft=150"); pg.wait_for_timeout(300)
    print('sincroniza:', pg.evaluate("document.querySelector('#srv-tabla').closest('.tabla-caja').scrollLeft"))
    pg.screenshot(path='/tmp/9k-barra-sup.png')
    pg.set_viewport_size({'width':1366,'height':768}); pg.wait_for_timeout(800)
    print('a 1366 barra oculta:', pg.evaluate("document.querySelector('#srv-tabla').closest('.tabla-caja').previousElementSibling.hidden"))
    print('errores:', err)
    b.close()
