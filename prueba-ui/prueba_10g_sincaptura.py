# Captura sin el módulo captura: /api/captura da 404 y la vista lo dice, con los botones apagados y sin errores de página.
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9k_filtros.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
FALLO={'cod':404}
def manejar10(route, request):
    if urlparse(request.url).path.startswith('/api/captura'):
        cuerpo='{"error":"no existe"}' if FALLO['cod']==404 else '{"error":"fallo de prueba"}'
        return route.fulfill(status=FALLO['cod'], body=cuerpo, headers={'content-type':'application/json'})
    return manejar3(route, request)
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e)))
    pg.route('http://127.0.0.1:47800/**', manejar10)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1200)
    ir(pg,'analisis'); pg.wait_for_timeout(500)
    ir(pg,'analisis:captura'); pg.wait_for_timeout(1500)
    nota=pg.text_content('#cap-estado')
    apagados=pg.is_disabled('#cap-iniciar') and pg.is_disabled('#cap-detener') and pg.is_disabled('#cap-carpeta')
    print('aviso de la captura:', 'OK' if 'no se cargó' in nota else 'FALLA', '|', nota)
    print('botones apagados:', 'OK' if apagados else 'FALLA')
    fila=pg.text_content('#cap-lista')
    print('tabla sin módulo:', 'OK' if 'No disponible' in fila else 'FALLA', '|', fila)
    # Un fallo pasajero (500) no debe decir que falta el módulo.
    FALLO['cod']=500; pg.evaluate("document.getElementById('cap-estado').textContent=''")
    ir(pg,'analisis:mapa'); pg.wait_for_timeout(600); ir(pg,'analisis:captura'); pg.wait_for_timeout(1500)
    nota2=pg.text_content('#cap-estado')
    print('con 500 no culpa al módulo:', 'OK' if 'no se cargó' not in nota2 else 'FALLA', '|', nota2)
    print('errores:', err)
    b.close()
