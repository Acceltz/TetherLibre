# Panel y Exposición sin el módulo seguridad: /api/seguridad da 404 y el estado no trae «vigilancia». La revisión se muestra
# como no disponible, sin botones; el resto del Panel (consumo por app) y de Exposición sigue. Con el módulo, igual que antes.
import json
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9k_filtros.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
estado.pop('vigilancia', None); estado['listasMalware']=0
MOD={'hay':False,'cod':404}; POST=[]
def manejar12(route, request):
    if urlparse(request.url).path=='/api/seguridad':
        if request.method=='POST': POST.append(1)
        if not MOD['hay']: return route.fulfill(status=MOD['cod'], body='{"error":"no existe"}' if MOD['cod']==404 else '{"error":"interno: x"}', headers={'content-type':'application/json'})
    return manejar3(route, request)
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e)))
    pg.on('console', lambda m: err.append(m.text) if m.type=='error' and '404' not in m.text else None)
    pg.route('http://127.0.0.1:47800/**', manejar12)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1200)
    ir(pg,'panel'); pg.wait_for_timeout(2500)
    t=pg.text_content('#p-rev-resumen')
    print('panel, revisión no disponible:', 'OK' if 'no se cargó' in t and pg.get_attribute('#p-rev-resumen','class')=='mal-t' and pg.is_disabled('#p-rev-revisar') else 'FALLA', '|', t)
    print('panel, consumo por app sigue:', 'OK' if pg.locator('#p-top > *').count()>0 else 'FALLA')
    vg=pg.eval_on_selector_all('#p-seguridad .dato','d=>d.map(x=>x.innerText.replace(/\\n/g,": "))')[-1]
    print('panel, vigilancia no disponible:', 'OK' if 'no se cargó' in vg else 'FALLA', '|', vg)
    print('panel, sin aviso de error:', 'OK' if pg.is_hidden('#aviso') else 'FALLA', '|', pg.text_content('#aviso-texto'))
    ir(pg,'exposicion'); pg.wait_for_timeout(1500)
    t=pg.text_content('#x-rev-resumen')
    print('exposición, revisión no disponible:', 'OK' if 'no se cargó' in t and pg.get_attribute('#x-rev-resumen','class')=='mal-t' and pg.is_disabled('#x-revisar') else 'FALLA', '|', t)
    print('exposición, puertos siguen:', 'OK' if pg.locator('#x-abiertos tr').count()==3 and pg.locator('#x-tunel .dato').count()==4 else 'FALLA')
    pg.click('#x-revisar', force=True); pg.wait_for_timeout(600)
    print('sin módulo, un clic no pide nada:', 'OK' if not POST else 'FALLA', POST)
    MOD['hay']=True; estado['vigilancia']={'t':'2026-01-01T12:30:00','n':143}; estado['listasMalware']=130000
    ir(pg,'panel'); pg.wait_for_timeout(4500)
    t=pg.text_content('#p-rev-resumen'); vg=pg.eval_on_selector_all('#p-seguridad .dato','d=>d.map(x=>x.innerText.replace(/\\n/g,": "))')[-1]
    print('con el módulo, panel normal:', 'OK' if 'no se cargó' not in t and 'listas de malware' in t and not pg.is_disabled('#p-rev-revisar') and '143 conexiones' in vg else 'FALLA', '|', t, '|', vg)
    ir(pg,'exposicion'); pg.wait_for_timeout(1500)
    print('con el módulo, exposición normal:', 'OK' if 'Revisado el' in pg.text_content('#x-rev-resumen') and not pg.is_disabled('#x-revisar') else 'FALLA')
    # Un fallo pasajero de la revisión no se atribuye a que falte la sección; la vigilancia sin vuelta todavía tampoco.
    MOD['hay']=False; MOD['cod']=500; estado['vigilancia']=None; err.clear()
    ir(pg,'panel'); pg.wait_for_timeout(4500)
    t=pg.text_content('#aviso-texto'); vg=pg.eval_on_selector_all('#p-seguridad .dato','d=>d.map(x=>x.innerText.replace(/\\n/g,": "))')[-1]
    print('error 500, aviso del fallo y no «no se cargó»:', 'OK' if 'interno: x' in t and 'no se cargó' not in pg.text_content('#p-rev-resumen') else 'FALLA', '|', t)
    print('vigilancia sin vuelta todavía:', 'OK' if 'no se cargó' not in vg and ('empezando' in vg or 'espera' in vg) else 'FALLA', '|', vg)
    MOD['cod']=404; ir(pg,'exposicion'); pg.wait_for_timeout(1500)
    print('exposición sin módulo tras una revisión pintada, sin tablas viejas:', 'OK' if pg.locator('#x-rev-listas .dato').count()==0 and pg.locator('#x-rev-programas tr').count()==0 and pg.locator('#x-rev-destinos tr').count()==0 else 'FALLA')
    print('errores:', [e for e in err if 'interno: x' not in e and 'status of 500' not in e])
    b.close()
