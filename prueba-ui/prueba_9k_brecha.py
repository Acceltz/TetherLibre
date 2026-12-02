import json, datetime
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9k_filtros.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
hoy=datetime.date.today()
dias=[{'fecha':str(hoy-datetime.timedelta(days=i)),'u':2e8*(i%3+1),'d':1.5e9*(i%4+1),'cu':1e8,'cd':4e8,'top':[{'app':'firefox.exe','b':9e8}],'horas':True,'sin':(i%3)*7200,'win':(i%3)*3e8} for i in range(12)]
BR=[{'desde':str(hoy)+'T00:00:00','hasta':str(hoy)+'T08:09:00','estado':'listo','total':6.1e8,'error':'','apps':[{'app':'chrome.exe','b':4e8},{'app':'svchost.exe','b':1.2e8},{'app':'OneDrive.exe','b':9e7}]},
    {'desde':str(hoy-datetime.timedelta(days=1))+'T22:30:00','hasta':str(hoy)+'T00:00:00','estado':'error','total':0,'error':'Windows no dejó leer su registro de uso de datos: prueba','apps':[]},
    {'desde':str(hoy)+'T15:48:00','hasta':str(hoy)+'T16:20:00','estado':'pendiente','total':0,'error':'','apps':[]}]
def manejar4(route, request):
    if urlparse(request.url).path=='/api/historial': return route.fulfill(status=200, body=json.dumps({'dias':dias,'cargando':0,'brechas':BR}), headers={'content-type':'application/json'})
    return manejar3(route, request)
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.route('http://127.0.0.1:47800/**', manejar4)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(2000)
    print('barra día con brecha:', pg.get_attribute('#p-hist button:nth-child(11)','title'))
    print('tabla brechas:', pg.eval_on_selector_all('#p-brechas tr','t=>t.map(r=>[...r.cells].map(c=>c.textContent+(c.title?" ["+c.title.slice(0,40)+"]":"")).join(" | "))'))
    pg.locator('#p-hist').scroll_into_view_if_needed(); pg.wait_for_timeout(300)
    pg.locator('#p-hist').locator('xpath=ancestor::div[contains(@class,"caja")]').screenshot(path='/tmp/9k-hist.png')
    pg.locator('#p-brechas-c').screenshot(path='/tmp/9k-brechas.png')
    print('errores:', err)
    b.close()
