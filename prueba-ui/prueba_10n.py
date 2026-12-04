# 10n: Medir velocidad en el Panel, Juegos › Partidas con icono y «Ver la red», Ajustes (Automático/Compartir/Separadas y
# celular solo para el juego), textos de dos redes con ping ICMP y saturación, y error de un módulo sin decir «no se cargó».
import json, base64
from urllib.parse import urlparse, parse_qs
from playwright.sync_api import sync_playwright
fuente=open('prueba_9i.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
c=open('prueba_cols.py',encoding='utf-8').read(); exec(c[c.index('GRUPO={'):c.index('def manejar(route, request):')])
estado['ajustes'].update({'prioridad':True,'prioAhorro':True,'prioManual':{'d':0,'u':0},'dosRedes':True,'modoRedes':'rapida','juegoCelular':False,'capacidad':{'d':6000000,'u':70000},'topeDescargas':0})
estado['modo']='celular'
estado['modulos']=[{'nombre':'prioridad','error':''},{'nombre':'velocidad','error':''},{'nombre':'juegos','error':''}]
m=lambda p: {'n':60,'mediana':p,'p95':p+8,'jitter':2.0,'perdida':0.0,'puntaje':p+12,'caida':False}
estado['prioridad']={'disponible':True,'encendida':True,'activa':True,'limD':1200000,'limU':500000,'usoD':900000,'usoU':20000,'recortes':2,'actual':48.0,'base':40.0,'cola':8.0,'umbral':19.0,'manual':False,'juego':'League of Legends','app':'League of Legends.exe','ip':'104.160.131.1','serie':[40,41,48],'top':[],'ahorro':'encendido','partida':{'juego':'League of Legends','desde':'2026-12-03T20:00:00','muestras':300}}
estado['dosRedes']={'encendida':True,'disponible':True,'activa':True,'segunda':{'nombre':'Wi-Fi','tipo':'Wi-Fi','red':'CASA-5G'},'juego':'celular','masivo':'wifi','descarga':'wifi','congelada':False,'failover':False,'elegida':True,
  'celular':m(42),'wifi':m(25),'capWifi':{'d':33000000,'u':5000000},'capCelular':{'d':6000000,'u':70000},'capWifiMedida':True,'modo':'rapida','juegoCelular':False,'saturado':True,'limite':False,'tope':0,'topeActivo':False,'reguladoWifi':False}
VELO={'estado':'sin medir','redes':{'pc':'La que usa el PC ahora','celular':'Datos del celular','wifi':'Wi-Fi CASA-5G'}}
PNG='data:image/png;base64,'+base64.b64encode(bytes.fromhex('89504e470d0a1a0a0000000d4948445200000001000000010806000000'+'1f15c4890000000d49444154789c6360f8cfc0000003010100c9fe92ef0000000049454e44ae426082')).decode()
PART={'lista':[{'inicio':'2026-12-03 20:00:00','fin':'2026-12-03 20:25:00','juego':'League of Legends','app':'League of Legends.exe','minutos':'25','red_juego':'celular','nombre_red':'Datos del celular','mediana_ms':'44','p95_ms':'59','jitter_ms':'3.1','perdida_pct':'0','picos':'1','prioridad':'si'},
  {'inicio':'2026-01-01 21:00:00','fin':'2026-01-01 21:23:00','juego':'Vuze','app':'','minutos':'23','red_juego':'wifi','mediana_ms':'231','p95_ms':'267','jitter_ms':'23.8','perdida_pct':'0','picos':'41','prioridad':'si'}],
  'iconos':{'League of Legends.exe':PNG},'conocidos':{'League of Legends.exe':'League of Legends','cs2.exe':'Counter-Strike 2'},'marcados':['Raro.exe'],'noJuegos':['Vuze.exe']}
PART['lista'][1]['app']='Vuze.exe'
DET=[{'minuto':'20:00','ping':44,'perdida':0,'cola':3,'bajada':5000,'subida':300,'demas':0,'limite':9600,'capacidad':'48000','red':'celular','nombre':'Datos del celular','demasPor':'wifi','masUso':'steam.exe 900 kb/s','ahorro':'encendido','prioridad':'si'},
  {'minuto':'20:01','ping':46,'perdida':1.2,'cola':5,'bajada':4000,'subida':200,'demas':0,'limite':None,'capacidad':'48000','red':'celular','nombre':'Datos del celular','demasPor':'wifi','masUso':'','ahorro':'encendido','prioridad':'si'}]
POST=[]; PEDIDOS=[]
def manejar10n(route, request):
    u=urlparse(request.url); p=u.path
    J=lambda b, s=200: route.fulfill(status=s, body=json.dumps(b), headers={'content-type':'application/json'})
    if p=='/api/velocidad':
        if request.method=='POST':
            POST.append(json.loads(request.post_data)); VELO.update({'estado':'midiendo','titulo':'Wi-Fi CASA-5G','fase':'bajada','d':2500000}); return J({'ok':True})
        return J(VELO)
    if p=='/api/juegos/partidas':
        q=parse_qs(u.query); PEDIDOS.append(q)
        return J(DET if 'inicio' in q else PART)
    if request.method=='POST' and p=='/api/accion': POST.append(json.loads(request.post_data)); return J({'ok':True})
    if request.method=='POST' and p=='/api/ajustes': POST.append(json.loads(request.post_data)); return J({'ok':True})
    return manejar2(route, request)
txt=lambda pg, s: ' | '.join(pg.eval_on_selector_all(s+' > *','d=>d.map(x=>x.innerText.replace(/\\n/g,": "))'))
ok=lambda c: 'OK' if c else 'FALLA'
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':900})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.add_init_script("window.__msgs=[];window.chrome=window.chrome||{};window.chrome.webview={postMessage:(m)=>window.__msgs.push(m)};")
    pg.route('http://127.0.0.1:47800/**', manejar10n)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(2000)
    opts=pg.eval_on_selector_all('#p-medir-red option','o=>o.map(x=>x.value+":"+x.textContent)')
    print('panel: redes para medir:', ok(opts==['pc:La que usa el PC ahora','celular:Datos del celular','wifi:Wi-Fi CASA-5G']), opts)
    pg.select_option('#p-medir-red','wifi'); pg.click('#p-medir'); pg.wait_for_timeout(1200)
    print('panel: medir manda la red y muestra el avance:', ok(POST[-1:]==[{'red':'wifi'}] and 'Midiendo Wi-Fi CASA-5G' in pg.text_content('#p-medir-res') and pg.is_disabled('#p-medir')), pg.text_content('#p-medir-res'))
    VELO.update({'estado':'listo','d':25000000,'u':4000000,'t':'2026-12-03T20:40:00'}); pg.wait_for_timeout(3600)
    print('panel: resultado:', ok('bajada 200' in pg.text_content('#p-medir-res') and not pg.is_disabled('#p-medir') and pg.input_value('#p-medir-red')=='wifi'), pg.text_content('#p-medir-res'))
    pg.click('#btn-juego'); pg.wait_for_timeout(1800)
    tr, tp = txt(pg,'#jg-redes'), txt(pg,'#jg-prio')
    print('modo juego, redes con ping ICMP, reparto y saturación:', ok('ping 42' in tr and 'automático' in tr and 'llenando' in tr and 'retardo web' not in tr and '(medida)' in tr), tr[:400])
    print('modo juego, cola y umbral:', ok('Cola de la red: 8 ms' in tp and '19 ms' in tp and 'Juegos › Partidas' in tp), tp[:300])
    pg.click('#btn-juego'); pg.wait_for_timeout(600)
    pg.click('.nav button[data-ir="juegos"]'); pg.wait_for_timeout(700)
    subs=pg.eval_on_selector_all('#subnav button','b=>b.map(x=>x.textContent)')
    print('juegos: pestañas Servidores y Partidas:', ok(subs==['Servidores','Partidas']), subs)
    pg.click('#subnav button[data-v="partidas"]'); pg.wait_for_timeout(1500)
    filas=pg.locator('#pt-lista tr').count(); img=pg.locator('#pt-lista img.icono-juego').count()
    print('partidas: dos filas, icono del juego que lo tiene:', ok(filas==2 and img==1), filas, img, txt(pg,'#pt-lista tr:first-child')[:200])
    apps=pg.eval_on_selector_all('#pt-apps tr','t=>t.map(x=>x.children[1].textContent+"="+x.children[2].textContent)')
    print('qué cuenta como juego: conocidos, marcados y no juegos:', ok(set(apps)=={'League of Legends.exe=Juego','cs2.exe=Juego','Raro.exe=Juego','Vuze.exe=No es juego'} and apps[-1]=='Vuze.exe=No es juego'), apps)
    POST.clear(); pg.click('#pt-apps tr:has-text("Raro.exe") button'); pg.wait_for_timeout(800); pg.click('#pt-apps tr:has-text("Vuze.exe") button'); pg.wait_for_timeout(800)
    print('qué cuenta como juego: botones:', ok({'accion':'no-es-juego','app':'Raro.exe'} in POST and {'accion':'quitar-no-juego','app':'Vuze.exe'} in POST), POST)
    pg.click('#pt-lista tr:first-child button'); pg.wait_for_timeout(1500)
    det=pg.locator('#pt-lista table.detalle tbody tr').count(); q=PEDIDOS[-1]
    print('ver la red: minuto a minuto con su rango:', ok(det==2 and q.get('inicio')==['2026-12-03 20:00:00'] and q.get('fin')==['2026-12-03 20:25:00']), det, q, txt(pg,'#pt-lista table.detalle tbody tr:first-child')[:250])
    pg.click('#pt-lista tr:first-child button'); pg.wait_for_timeout(500)
    print('ver la red: se cierra:', ok(pg.locator('#pt-lista table.detalle').count()==0))
    ir(pg,'ajustes'); pg.wait_for_timeout(1200)
    mod=pg.eval_on_selector_all('#aj-modo input','i=>i.map(x=>x.value+(x.checked?"*":""))')
    print('ajustes: tres modos, Automático marcado:', ok(mod==['rapida*','compartir','separar']), mod)
    POST.clear(); pg.click('#aj-juego-cel'); pg.click('#aj-modo input[value="compartir"]'); pg.wait_for_timeout(1000)
    print('ajustes: celular solo para el juego y Compartir se guardan:', ok({'juegoCelular':True} in POST and {'modoRedes':'compartir'} in POST), POST)
    print('ajustes: tope vacío = sin tope:', ok(pg.input_value('#aj-tope')==''))
    estado.pop('prioridad'); estado.pop('dosRedes'); estado['modulos'][0]['error']='estado: falló algo'
    pg.wait_for_timeout(4000); ir(pg,'juegos'); pg.click('#subnav button[data-v="juegos"]'); pg.wait_for_timeout(1500)
    t=txt(pg,'#j-prio')
    print('módulo cargado con error: lo dice sin «no se cargó»:', ok('por un error' in t and 'falló algo' in t and 'no se cargó' not in t), t)
    print('errores:', err)
    b.close()
