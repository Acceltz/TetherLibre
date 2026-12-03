# Ajustes sin el módulo torrents: el estado no trae «torrent»; las tres opciones de torrents quedan apagadas, se dice por qué y
# no se manda nada. Con el módulo (aunque «torrent» venga vacío en la primera vuelta) todo sigue igual que antes.
import json
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9k_filtros.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
estado['ajustes']['torrent']={'lan':True,'entrantes':False,'limite':300}
estado.pop('torrent', None)
POST=[]
def manejar11(route, request):
    if request.method=='POST' and urlparse(request.url).path=='/api/ajustes':
        POST.append(json.loads(request.post_data))
        return route.fulfill(status=200, body='{"ok":true}', headers={'content-type':'application/json'})
    return manejar3(route, request)
err=[]
IDS=['#aj-t-lan','#aj-t-ent','#aj-t-lim','#aj-t-guardar']
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.route('http://127.0.0.1:47800/**', manejar11)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1200)
    ir(pg,'ajustes'); pg.wait_for_timeout(1200)
    nota=pg.text_content('#aj-t-estado')
    print('sin módulo, aviso:', 'OK' if 'no se cargó' in nota and pg.get_attribute('#aj-t-estado','class')=='mal-t' else 'FALLA', '|', nota)
    print('sin módulo, opciones apagadas:', 'OK' if all(pg.is_disabled(i) for i in IDS) else 'FALLA')
    op=pg.evaluate("getComputedStyle(document.getElementById('aj-t-lan')).opacity")
    print('sin módulo, el interruptor se ve apagado:', 'OK' if op=='0.45' else 'FALLA', op)
    print('sin módulo, muestra lo guardado:', 'OK' if pg.get_attribute('#aj-t-lan','aria-checked')=='true' and pg.input_value('#aj-t-lim')=='300' else 'FALLA')
    pg.click('#aj-t-lan', force=True); pg.wait_for_timeout(800)
    print('sin módulo, un clic no manda nada:', 'OK' if not any('torrent' in x for x in POST) else 'FALLA', POST)
    print('las demás opciones siguen activas:', 'OK' if not pg.is_disabled('#aj-torrent') else 'FALLA')
    estado['torrent']=None; pg.wait_for_timeout(4500)
    nota2=pg.text_content('#aj-t-estado')
    print('con el módulo y «torrent» vacío:', 'OK' if 'no se cargó' not in nota2 and not any(pg.is_disabled(i) for i in IDS) else 'FALLA', '|', nota2)
    pg.click('#aj-t-ent'); pg.wait_for_timeout(1300)
    print('con el módulo se guarda:', 'OK' if any(x.get('torrent',{}).get('entrantes') is True for x in POST) else 'FALLA', POST)
    print('errores:', err)
    b.close()
