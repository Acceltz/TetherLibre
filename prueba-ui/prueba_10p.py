# 10p: botón «Reiniciar conexión» en Panel › Estado y aviso del adaptador (error 654 de Wintun) cuando el PC queda sin él.
import json, time
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9i.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
c=open('prueba_cols.py',encoding='utf-8').read(); exec(c[c.index('GRUPO={'):c.index('def manejar(route, request):')])
AVISO='Windows no deja crear el adaptador de TetherLibre: el controlador anterior sigue en memoria. Reinicia Windows. Mientras tanto el PC usa su red normal sin TetherLibre; se reintenta cada 3 minutos.'
estado.update({'fase':'detenido','quiere':False,'modo':None,'adaptador':AVISO})
POST=[]
def manejar10p(route, request):
    p=urlparse(request.url).path
    if request.method=='POST' and p=='/api/reiniciar-conexion':
        POST.append(p)
        return route.fulfill(status=200, body=json.dumps({'ok':True}), headers={'content-type':'application/json'})
    return manejar2(route, request)
ok=lambda c: 'OK' if c else 'FALLA'
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':900})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.add_init_script("window.__msgs=[];window.chrome=window.chrome||{};window.chrome.webview={postMessage:(m)=>window.__msgs.push(m)};")
    pg.route('http://127.0.0.1:47800/**', manejar10p)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(2000)
    print('panel: botón en la caja Estado:', ok(pg.is_visible('#p-reiniciar') and pg.text_content('#p-reiniciar')=='Reiniciar conexión'), pg.text_content('#p-reiniciar'))
    print('panel: sin adaptador, el mensaje lo dice:', ok(pg.text_content('#p-mensaje')==AVISO), pg.text_content('#p-mensaje'))
    pg.evaluate("window.__b=[];new MutationObserver(()=>{const x=document.getElementById('p-reiniciar');window.__b.push(x.textContent+'/'+x.disabled)}).observe(document.getElementById('p-reiniciar'),{childList:true,attributes:true,characterData:true,subtree:true})")
    pg.click('#p-reiniciar'); pg.wait_for_timeout(250)
    hist=pg.evaluate('window.__b')
    print('mientras reinicia, botón apagado:', ok('Reiniciando…/true' in hist), hist)
    pg.wait_for_timeout(1500)
    print('pide el reinicio una vez y el botón vuelve:', ok(POST==['/api/reiniciar-conexion'] and not pg.is_disabled('#p-reiniciar') and pg.text_content('#p-reiniciar')=='Reiniciar conexión'), POST)
    estado.update({'adaptador':'','modo':'monitor'}); pg.wait_for_timeout(2500)
    print('con el adaptador bien vuelve el texto de siempre:', ok(pg.text_content('#p-mensaje')=='Registrando el tráfico de la red actual.'), pg.text_content('#p-mensaje'))
    estado.update({'fase':'error','quiere':True,'mensaje':AVISO,'adaptador':AVISO}); pg.wait_for_timeout(2500)
    print('con datos del celular pedidos, el error trae el aviso:', ok(pg.text_content('#p-mensaje')==AVISO and pg.text_content('#p-fase')=='Error'), pg.text_content('#p-fase'))
    caja=pg.eval_on_selector('#p-reiniciar','x=>{const r=x.getBoundingClientRect(),c=x.closest(".caja").getBoundingClientRect();return r.right<=c.right && r.top>=c.top && r.height<40}')
    print('el botón cabe en la caja:', ok(caja))
    pg.screenshot(path='/tmp/p10p.png')
    b.close()
print('errores de página:', err if err else 'ninguno')
