import json
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9l_nav.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
juegos['enVivo'][0]['resultado']={'estado':'listo','mediana':38.4,'min':35,'jitter':2.1,'perdida':0,'picos':0,'desde':'celular','t':'17:30:00'}
estado['limite']={'dia':850.0,'mes':3100.0,'desde':'2026-12-01','topeDia':1024.0,'topeMes':10240.0,'accion':'avisar'}
POST=[]
def manejar8(route, request):
    if request.method=='POST' and urlparse(request.url).path=='/api/ajustes': POST.append(request.post_data)
    return manejar3(route, request)
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.add_init_script("window.__msgs=[];window.chrome=window.chrome||{};window.chrome.webview={postMessage:(m)=>window.__msgs.push(m)};")
    pg.route('http://127.0.0.1:47800/**', manejar8)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1500)
    ir(pg,'conexiones'); pg.wait_for_timeout(500)
    pg.click('#btn-juego'); pg.wait_for_timeout(2000)
    print('vista:', pg.evaluate('document.querySelector(".vista:not([hidden])").dataset.vista'), '| menú visible:', pg.is_visible('.riel'), '| título:', pg.text_content('#titulo'))
    print('ping:', pg.text_content('#jg-ping-t'), pg.text_content('#jg-ping'), pg.text_content('#jg-ping-d'), '| jitter', pg.text_content('#jg-jitter'))
    print('estado:', pg.eval_on_selector_all('#jg-estado .dato','d=>d.map(x=>x.innerText.replace(/\\n/g,": "))'))
    estado['alertas']=estado['alertas']+[{'id':2,'t':'2026-12-02T17:31:00','msg':'Primera vez que Spotify.exe usa internet.','tipo':'aviso','ir':'apps'},{'id':3,'t':'2026-12-02T17:32:00','msg':'Posible malware: x.exe se conectó a 6.6.6.6','tipo':'seguridad','ir':'conexiones?app=x.exe'}]
    pg.wait_for_timeout(2500)
    print('notificaciones:', pg.evaluate('window.__msgs.filter(m=>m.startsWith("notificar"))'), '| avisos:', pg.eval_on_selector_all('#jg-avisos .dato','d=>d.map(x=>x.innerText.replace(/\\n/g," "))'))
    pg.screenshot(path='/tmp/9l-juego.png')
    pg.reload(); pg.wait_for_timeout(1500); print('tras recargar sigue:', pg.evaluate('document.querySelector(".vista:not([hidden])").dataset.vista'))
    pg.click('#btn-juego'); pg.wait_for_timeout(800)
    print('al salir vuelve a:', pg.evaluate('document.querySelector(".vista:not([hidden])").dataset.vista'), '| menú:', pg.is_visible('.riel'), '| POST:', POST)
    print('errores:', err)
    b.close()
