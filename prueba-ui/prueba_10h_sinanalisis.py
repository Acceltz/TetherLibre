# Análisis sin el módulo analisis: /api/analisis da 404 y el panel lo dice (protocolos, conversaciones, gráfica y mapa);
# DNS y Captura siguen; un fallo pasajero (500) no culpa al módulo; sin errores de página.
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9k_mapa.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
FALLO={'cod':404}
estado_geo['n']=1   # la base de países ya está: el mapa pide los extremos
def manejar10(route, request):
    if urlparse(request.url).path=='/api/analisis':
        cuerpo='{"error":"no existe"}' if FALLO['cod']==404 else '{"error":"fallo de prueba"}'
        return route.fulfill(status=FALLO['cod'], body=cuerpo, headers={'content-type':'application/json'})
    return manejar5(route, request)
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e)))
    pg.route('http://127.0.0.1:47800/**', manejar10)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1200)
    ir(pg,'analisis'); pg.wait_for_timeout(500)
    for v in ['protocolos','conversaciones','grafica','mapa']:
        pg.evaluate("document.getElementById('aviso-texto').textContent=''")
        ir(pg,'analisis:'+v); pg.wait_for_timeout(1500)
        t=pg.text_content('#aviso-texto')
        print(v+':', 'OK' if 'no se cargó' in t and not pg.is_hidden('#aviso') else 'FALLA', '|', t)
    ir(pg,'analisis:dns'); pg.wait_for_timeout(1200)
    print('dns sigue:', 'OK' if pg.locator('#an-dns tr').count()>0 else 'FALLA')
    ir(pg,'analisis:captura'); pg.wait_for_timeout(1200)
    print('captura sigue:', 'OK' if pg.locator('#cap-lista tr').count()>0 else 'FALLA', '|', pg.text_content('#cap-estado'))
    FALLO['cod']=500; pg.evaluate("document.getElementById('aviso-texto').textContent=''")
    ir(pg,'analisis:protocolos'); pg.wait_for_timeout(1500)
    t=pg.text_content('#aviso-texto')
    print('con 500 no culpa al módulo:', 'OK' if 'no se cargó' not in t and 'fallo de prueba' in t else 'FALLA', '|', t)
    print('errores:', err)
    b.close()
