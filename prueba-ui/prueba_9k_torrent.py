import json
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9k_filtros.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
estado['ajustes']['torrent']={'lan':False,'entrantes':False,'limite':0}
estado['torrent']={'programas':['qbittorrent.exe','Vuze.exe'],'reglas':0,'mb':1000.0,'tope':False,'error':''}
POST=[]
def manejar6(route, request):
    p=urlparse(request.url).path
    if request.method=='POST' and p=='/api/ajustes':
        b=json.loads(request.post_data); POST.append(b)
        if 'torrent' in b: estado['ajustes']['torrent']=b['torrent']; estado['torrent']['reglas']=(4 if b['torrent']['lan'] else 0)+(2 if b['torrent']['entrantes'] else 0)
        return route.fulfill(status=200, body='{"ok":true}', headers={'content-type':'application/json'})
    return manejar3(route, request)
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.route('http://127.0.0.1:47800/**', manejar6)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1200)
    pg.click('.nav button[data-ir="ajustes"]'); pg.wait_for_timeout(1200)
    print('de fábrica:', pg.get_attribute('#aj-t-lan','aria-checked'), pg.get_attribute('#aj-t-ent','aria-checked'), repr(pg.input_value('#aj-t-lim')), '|', pg.text_content('#aj-t-estado'))
    pg.click('#aj-t-lan'); pg.wait_for_timeout(1300); pg.click('#aj-t-ent'); pg.wait_for_timeout(1300)
    pg.fill('#aj-t-lim','2000'); pg.press('#aj-t-lim','Enter'); pg.wait_for_timeout(1300)
    print('POST:', POST)
    print('después:', pg.get_attribute('#aj-t-lan','aria-checked'), pg.get_attribute('#aj-t-ent','aria-checked'), pg.input_value('#aj-t-lim'), '|', pg.text_content('#aj-t-estado'))
    pg.locator('#aj-t-lan').locator('xpath=ancestor::div[contains(@class,"caja")]').screenshot(path='/tmp/9k-torrent.png')
    print('errores:', err)
    b.close()
