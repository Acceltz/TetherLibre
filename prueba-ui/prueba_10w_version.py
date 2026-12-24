# 10w: aviso de versión nueva publicada en GitHub, «Bajar e instalar» y su ajuste.
import json, time
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9i.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
c=open('prueba_cols.py',encoding='utf-8').read(); exec(c[c.index('GRUPO={'):c.index('def manejar(route, request):')])
N={'actual':'10w','nueva':'10x','bytes':900000,'estado':'consultada','error':'','t':'2026-01-01T12:00:00','puede':True,'pagina':'github.com/Acceltz/TetherLibre/releases'}
estado['novedad']=N; estado['actualizacion']=[]
POST=[]
def manejar10w(route, request):
    p=urlparse(request.url).path
    if request.method=='POST' and p in ('/api/novedad','/api/ajustes'):
        POST.append((p,json.loads(request.post_data)))
        return route.fulfill(status=200, body=json.dumps({'ok':True}), headers={'content-type':'application/json'})
    return manejar2(route, request)
ok=lambda c: 'OK' if c else 'FALLA'
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':900})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.route('http://127.0.0.1:47800/**', manejar10w)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1800)
    txt=lambda s: pg.text_content(s)
    print('avisa de la versión nueva:', ok('10x' in txt('#actualiza-texto') and txt('#actualiza-btn')=='Bajar e instalar' and pg.is_visible('#actualiza-btn')), txt('#actualiza-texto'))
    pg.screenshot(path='/tmp/p10w.png')
    pg.click('#actualiza-btn'); pg.wait_for_timeout(300)
    print('el botón pide bajarla:', ok(POST[-1]==('/api/novedad',{'accion':'instalar'})), POST)
    N['estado']='bajando'; pg.wait_for_timeout(1500)
    print('mientras baja lo dice y no hay botón:', ok('Bajando la versión 10x' in txt('#actualiza-texto') and not pg.is_visible('#actualiza-btn')), txt('#actualiza-texto'))
    N.update(estado='consultada',puede=False); pg.wait_for_timeout(1500)
    print('sin carpeta blindada manda a GitHub:', ok('github.com' in txt('#actualiza-texto') and not pg.is_visible('#actualiza-btn')), txt('#actualiza-texto'))
    N.update(puede=True,nueva=''); ir(pg,'ajustes'); pg.wait_for_timeout(1500)
    print('al día no avisa y Ajustes lo dice:', ok(not pg.is_visible('#actualiza') and 'Es la más reciente' in txt('#aj-version-nota')), txt('#aj-version-nota'))
    pg.locator('#aj-version').scroll_into_view_if_needed(); pg.screenshot(path='/tmp/p10w-ajustes.png')
    pg.click('#aj-version-buscar'); pg.click('#aj-version'); pg.wait_for_timeout(300)
    print('buscar ahora y apagar la búsqueda:', ok(('/api/novedad',{'accion':'buscar'}) in POST and ('/api/ajustes',{'buscarVersion':False}) in POST), POST[-2:])
    N['error']='No se pudo consultar GitHub: sin red'; pg.wait_for_timeout(1500); print('muestra el error:', ok('sin red' in txt('#aj-version-nota')))
    del estado['novedad']; pg.wait_for_timeout(1500); print('sin el módulo lo dice:', ok('no se cargó' in txt('#aj-version-nota') and pg.is_disabled('#aj-version-buscar')))
    b.close()
print('errores de página:', err if err else 'ninguno')
