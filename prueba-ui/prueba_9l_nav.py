import json
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9k_filtros.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
estado.update({'arranque':'2026-01-01T12:00:00','appsHoy':78,'vigilancia':{'t':'2026-01-01T12:30:00','n':143},'listasMalware':130000,
 'alertas':[{'id':1,'t':'2026-12-02T17:05:00','msg':'Posible malware: raro se conectó a 198.51.100.141, que aparece en IPsum. Tócalo para cortarlo o bloquearlo.','tipo':'seguridad','ir':'conexiones?app=raro'}]})
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.route('http://127.0.0.1:47800/**', manejar3)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1500)
    print('nav:', pg.eval_on_selector_all('.nav button','b=>b.map(x=>x.textContent)'))
    print('estado:', pg.eval_on_selector_all('#p-estado .dato','d=>d.map(x=>x.innerText.replace(/\\n/g,": "))'))
    print('vigilancia:', pg.eval_on_selector_all('#p-seguridad .dato','d=>d.map(x=>x.innerText.replace(/\\n/g,": "))')[-1])
    pg.locator('#p-estado').locator('xpath=..').screenshot(path='/tmp/9l-estado.png')
    pg.click('.nav button[data-ir="trafico"]'); pg.wait_for_timeout(1000)
    print('trafico pestañas:', pg.eval_on_selector_all('#subnav button','b=>b.map(x=>x.textContent+(x.getAttribute("aria-pressed")==="true"?"*":""))'), '| vista:', pg.evaluate('document.querySelector(".vista:not([hidden])").dataset.vista'))
    pg.click('#subnav button[data-v="analisis:mapa"]'); pg.wait_for_timeout(800)
    print('mapa →', pg.evaluate('document.querySelector(".vista:not([hidden])").dataset.vista'), pg.evaluate('[...document.querySelectorAll(".an-panel")].filter(x=>!x.hidden).map(x=>x.dataset.sub)'))
    pg.click('.nav button[data-ir="seguridad"]'); pg.wait_for_timeout(800)
    print('seguridad:', pg.eval_on_selector_all('#subnav button','b=>b.map(x=>x.textContent+(x.getAttribute("aria-pressed")==="true"?"*":""))'))
    pg.click('#subnav button[data-v="reglas"]'); pg.wait_for_timeout(1000)
    print('reglas visible:', pg.is_visible('#aj-reglas'), pg.is_visible('#dom-nuevo'), pg.is_visible('#aj-limapps'))
    pg.click('.nav button[data-ir="trafico"]'); pg.wait_for_timeout(600)
    print('vuelve a la última de Tráfico:', pg.evaluate('[...document.querySelectorAll("#subnav button")].find(x=>x.getAttribute("aria-pressed")==="true").dataset.v'))
    pg.screenshot(path='/tmp/9l-trafico.png')
    pg.click('#aviso-ver') if pg.is_visible('#aviso-ver') else None
    pg.evaluate("window.dispatchEvent(new Event('x'))")
    print('errores:', err)
    b.close()
