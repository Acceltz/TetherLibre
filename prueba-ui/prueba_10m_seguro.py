# 10m: cada hallazgo de la revisión (riesgo o revisar) trae «Es seguro» y uno ya marcado, «Deshacer»; el aviso de un destino
# peligroso en el momento trae «Es seguro». Cada clic pide al motor la clave del hallazgo y la tabla se vuelve a pintar.
import json
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_cols.py',encoding='utf-8').read()
exec(fuente[:fuente.index('def manejar')])
fuente=fuente[fuente.index('GRUPO='):]; exec(fuente[:fuente.index('def manejar')])
SEG=set(); POST=[]
def nivel(clave, n): return 'seguro' if clave in SEG else n
def revision():
    d=[('destino|198.51.100.138',{'destino':'198.51.100.138','lista':'Spamhaus DROP (redes secuestradas o de delincuentes)','nivel':'riesgo'}),
       ('destino|cdn.Malo.com',{'destino':'cdn.Malo.com','lista':'CERT Polska','nivel':'riesgo'})]
    s=[('senal|raro.exe|pool.minexmr.com (1.2.3.4:4444)',{'app':'Raro.exe','destino':'pool.minexmr.com (1.2.3.4:4444)','motivo':'Conexión típica de minería de criptomonedas','nivel':'revisar'})]
    p=[('programa|c:\\users\\usuario\\appdata\\local\\programs\\vuze\\vuze.exe',{'app':'Vuze.exe','ruta':'C:\\Users\\usuario\\AppData\\Local\\Programs\\Vuze\\Vuze.exe','firma':'NotSigned','editor':'','mb':100.0,'nivel':'revisar','motivos':['sin firma digital']}),
       ('programa|c:\\steam\\steam.exe',{'app':'steam.exe','ruta':'C:\\Steam\\steam.exe','firma':'Valid','editor':'Valve','mb':1.0,'nivel':'normal','motivos':[]})]
    m=lambda l:[dict(x, nivel=nivel(k.lower(), x['nivel'])) for k,x in l]
    return {'estado':'lista','resultado':{'t':'2026-01-01T12:00:00','periodo':'hoy','resumen':'%d marcados como seguros.'%len(SEG),'listas':[{'nombre':'Spamhaus DROP','entradas':1500,'actualizada':'2026-01-01 10:00','error':''}],
        'destinos':m(d),'senales':m(s),'programas':m(p)},'seguros':sorted(SEG)}
def manejar(route, request):
    p=urlparse(request.url).path
    if p in ('/','/app.js','/app.css') or p.startswith('/vistas/'):
        f={'/':'index.html','/app.js':'app.js','/app.css':'app.css'}.get(p, p[1:])
        ct={'/':'text/html; charset=utf-8','/app.js':'text/javascript; charset=utf-8','/app.css':'text/css; charset=utf-8'}.get(p, 'text/javascript; charset=utf-8')
        return route.fulfill(status=200, body=open(f'{UI}/{f}','rb').read(), headers={'content-type':ct,'content-security-policy':CSP})
    J=lambda o, c=200: route.fulfill(status=c, body=json.dumps(o), headers={'content-type':'application/json'})
    if p=='/api/seguridad':
        if request.method=='POST':
            b=json.loads(request.post_data or '{}'); POST.append(b)
            if 'seguro' in b:
                if not str(b['seguro']).startswith(('destino|','programa|','senal|')): return J({'error':'hallazgo no válido'},400)
                (SEG.add if b.get('si') else SEG.discard)(b['seguro'])
            return J({'ok':True})
        return J(revision())
    if p in ('/api/apps','/api/servidores'): return J({'lista':[],'cargando':0})
    if p in RUTAS: return J(RUTAS[p])
    return J({'ok':True})
err=[]
fila=lambda pg, tabla, texto: pg.locator(f'#{tabla} tr', has_text=texto)
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':768})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.route('http://127.0.0.1:47800/**', manejar)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1500)
    ir(pg,'exposicion'); pg.wait_for_timeout(1500)
    print('sin nada marcado no se ve la lista de seguros:', 'OK' if pg.is_hidden('#x-seg-caja') else 'FALLA')
    f=fila(pg,'x-rev-destinos','198.51.100.138')
    print('destino de riesgo con «Es seguro»:', 'OK' if f.locator('button', has_text='Es seguro').count()==1 else 'FALLA')
    print('señal con «Es seguro»:', 'OK' if fila(pg,'x-rev-destinos','pool.minexmr.com').locator('button', has_text='Es seguro').count()==1 else 'FALLA')
    print('programa sin firma con «Es seguro»:', 'OK' if fila(pg,'x-rev-programas','Vuze.exe').locator('button', has_text='Es seguro').count()==1 else 'FALLA')
    f.locator('button', has_text='Es seguro').click(); pg.wait_for_timeout(800)
    f=fila(pg,'x-rev-destinos','198.51.100.138')
    print('clic: manda la clave del destino', 'OK' if POST[-1]=={'seguro':'destino|198.51.100.138','si':True} else 'FALLA', POST[-1])
    print('y la fila queda «seguro» con «Deshacer»:', 'OK' if f.locator('.etq', has_text='seguro').count()==1 and f.locator('button', has_text='Deshacer').count()==1 and f.locator('button', has_text='Es seguro').count()==0 else 'FALLA', f.inner_text())
    print('aviso de confirmación:', 'OK' if 'Marcado como seguro' in pg.text_content('#aviso-texto') else 'FALLA', pg.text_content('#aviso-texto'))
    print('el resumen se vuelve a pintar:', 'OK' if '1 marcados como seguros' in pg.text_content('#x-rev-resumen') else 'FALLA', pg.text_content('#x-rev-resumen'))
    fila(pg,'x-rev-destinos','cdn.Malo.com').locator('button', has_text='Es seguro').click(); pg.wait_for_timeout(600)
    print('un dominio va en minúsculas:', 'OK' if POST[-1]=={'seguro':'destino|cdn.malo.com','si':True} else 'FALLA', POST[-1])
    fila(pg,'x-rev-programas','Vuze.exe').locator('button', has_text='Es seguro').click(); pg.wait_for_timeout(600)
    print('un programa va con su ruta en minúsculas:', 'OK' if POST[-1]=={'seguro':'programa|c:\\users\\usuario\\appdata\\local\\programs\\vuze\\vuze.exe','si':True} else 'FALLA', POST[-1])
    fila(pg,'x-rev-destinos','pool.minexmr.com').locator('button', has_text='Es seguro').click(); pg.wait_for_timeout(600)
    print('una señal va con programa y destino:', 'OK' if POST[-1]=={'seguro':'senal|raro.exe|pool.minexmr.com (1.2.3.4:4444)','si':True} else 'FALLA', POST[-1])
    fila(pg,'x-rev-destinos','198.51.100.138').locator('button', has_text='Deshacer').click(); pg.wait_for_timeout(800)
    f=fila(pg,'x-rev-destinos','198.51.100.138')
    print('«Deshacer» la quita y vuelve a «riesgo»:', 'OK' if POST[-1]=={'seguro':'destino|198.51.100.138','si':False} and f.locator('.etq', has_text='riesgo').count()==1 and f.locator('button', has_text='Es seguro').count()==1 else 'FALLA', f.inner_text())
    pg.check('#x-rev-todos'); pg.wait_for_timeout(300)
    print('un programa normal no trae el botón:', 'OK' if fila(pg,'x-rev-programas','steam.exe').locator('button', has_text='Es seguro').count()==0 else 'FALLA')
    # Aviso en el momento
    n=len(POST); ids=max([a['id'] for a in estado.get('alertas') or []] or [0])
    estado['alertas']=(estado.get('alertas') or [])+[{'id':ids+1,'t':'2026-12-03T16:30:00','tipo':'seguridad','msg':'Posible malware: Vuze.exe se conectó a 9.9.9.9, que aparece en IPsum.','ir':'conexiones?app=Vuze.exe','seguro':'destino|9.9.9.9'}]
    pg.wait_for_timeout(5000)
    print('el aviso trae «Es seguro»:', 'OK' if pg.is_visible('#aviso-seguro') and pg.is_visible('#aviso-ver') else 'FALLA', pg.text_content('#aviso-texto'))
    pg.click('#aviso-seguro'); pg.wait_for_timeout(800)
    print('clic en el aviso: manda su clave', 'OK' if len(POST)==n+1 and POST[-1]=={'seguro':'destino|9.9.9.9','si':True} else 'FALLA', POST[n:])
    print('y el botón se oculta:', 'OK' if pg.is_hidden('#aviso-seguro') and 'Marcado como seguro' in pg.text_content('#aviso-texto') else 'FALLA')
    estado['alertas']=estado['alertas']+[{'id':ids+2,'t':'2026-12-03T16:31:00','tipo':'aviso','msg':'Primera vez que x.exe usa internet.','ir':'apps'}]
    pg.wait_for_timeout(5000)
    print('un aviso sin clave no trae «Es seguro»:', 'OK' if pg.is_hidden('#aviso-seguro') and 'Primera vez' in pg.text_content('#aviso-texto') else 'FALLA')
    ir(pg,'exposicion'); pg.wait_for_timeout(1500)
    caja=pg.locator('#x-rev-seguros .dato', has_text='Destino 9.9.9.9')
    print('lo marcado desde el aviso sale en «Marcados como seguros» con «Deshacer»:', 'OK' if pg.is_visible('#x-seg-caja') and caja.count()==1 and caja.locator('button', has_text='Deshacer').count()==1 else 'FALLA', pg.inner_text('#x-rev-seguros'))
    print('y también la señal y el programa marcados antes:', 'OK' if pg.locator('#x-rev-seguros .dato', has_text='Señal de raro.exe hacia pool.minexmr.com').count()==1 and pg.locator('#x-rev-seguros .dato', has_text='Programa c:\\users').count()==1 else 'FALLA')
    caja.locator('button', has_text='Deshacer').click(); pg.wait_for_timeout(800)
    print('«Deshacer» desde la lista lo quita:', 'OK' if POST[-1]=={'seguro':'destino|9.9.9.9','si':False} and pg.locator('#x-rev-seguros .dato', has_text='9.9.9.9').count()==0 else 'FALLA', POST[-1])
    print('errores:', err)
    b.close()
