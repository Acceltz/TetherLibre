import json, math, random, sys
from playwright.sync_api import sync_playwright
UI='/home/claude/kit/TetherLibre/ui'
CSP="default-src 'none'; script-src 'self'; style-src 'self'; font-src data:; img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"
random.seed(3)
serieD=[int(400000+300000*math.sin(i/9)+random.random()*200000) for i in range(120)]
serieU=[int(40000+20000*math.sin(i/7)+random.random()*15000) for i in range(120)]
estado={"vigilancia":None,"prioridad":None,"dosRedes":None,"celApps":None,"fase":"conectado","mensaje":"Conectado","quiere":True,"desde":"2026-01-01T12:00:00","celular":{"marca":"Marca","modelo":"Modelo X","android":"14","abi":"arm64-v8a","operador":"Operador","red":"4G · LTE","bateria":76,"temperatura":33.4,"cargando":True},
 "velocidad":{"u":serieU[-1],"d":serieD[-1]},"serieU":serieU,"serieD":serieD,"sesion":{"u":48_300_000,"d":1_243_000_000},"hoy":{"u":61_000_000,"d":1_802_000_000},"conexiones":37,
 "ajustes":{"discreto":True,"dns":"cloudflare","bloqueadas":["OneDrive.exe"],"monitoreo":True},"modo":"celular","red":"Datos del celular por USB","celSesion":{"u":48_300_000,"d":1_243_000_000},"hoyCel":{"u":52_000_000,"d":1_400_000_000},"version":"1.14.7","motorNuevo":False,"redes":[{"nombre":"Wi-Fi","descripcion":"Adaptador Wi-Fi","tipo":"Wi-Fi","red":"CASA-5G","categoria":"Private","conectividad":"Internet","ipv4":["192.168.1.37/24"],"ipv6":["2001:db8:a1b2::5"],"puerta":["192.168.1.1"],"dns":["192.168.1.1"],"mac":"02:00:00:11:22:33","velocidad":866700000,"metrica":35,"rx":2.1e9,"tx":3.1e8,"bajada":51200,"subida":8000,"wifi":{"ssid":"CASA-5G","senal":"88%","radio":"802.11ax","banda":"5 GHz","canal":"44","bajada":"866.7","subida":"866.7","seguridad":"WPA2-Personal"},"principal":False},{"nombre":"TetherLibre","descripcion":"TetherLibre Tunnel","tipo":"TetherLibre","red":"","categoria":"","conectividad":"","ipv4":["172.19.0.1/30"],"ipv6":[],"puerta":[],"dns":["172.19.0.2"],"mac":"","velocidad":10000000000,"metrica":-1,"rx":5e8,"tx":6e7,"bajada":300000,"subida":20000,"wifi":None,"principal":True},{"nombre":"Ethernet 2","descripcion":"Remote NDIS based Internet Sharing Device","tipo":"USB","red":"Red 2","categoria":"Public","conectividad":"Solo red local","ipv4":["192.168.42.7/24"],"ipv6":[],"puerta":["192.168.42.129"],"dns":["192.168.42.129"],"mac":"02:00:00:33:44:55","velocidad":425984000,"metrica":60,"rx":1e6,"tx":2e5,"bajada":0,"subida":0,"wifi":None,"principal":False}],"ui":"1.2.3",
 "seguridad":{"carpeta":"blindada","integridad":"verificada","rechazos":2,"bloqueada":False,"ultimo":"","canal":"SOCKS5 con clave de sesión","api":"clave de 256 bits"}}
apps=[{"app":"chrome.exe","ruta":"C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe","u":31e6,"d":980e6,"activas":24,"bloqueada":False},
 {"app":"Spotify.exe","ruta":"C:\\Users\\usuario\\AppData\\Roaming\\Spotify\\Spotify.exe","u":2e6,"d":210e6,"activas":3,"bloqueada":False},
 {"app":"Discord.exe","ruta":"C:\\Users\\usuario\\AppData\\Local\\Discord\\app-1.0.9\\Discord.exe","u":9e6,"d":120e6,"activas":5,"bloqueada":False},
 {"app":"Conexiones breves","ruta":"","u":3e6,"d":44e6,"activas":0,"bloqueada":False},
 {"app":"svchost.exe","ruta":"C:\\Windows\\System32\\svchost.exe","u":1e6,"d":12e6,"activas":2,"bloqueada":False},
 {"app":"OneDrive.exe","ruta":"","u":0,"d":0,"activas":0,"bloqueada":True}]
cons=[{"id":"3f2b6a1e-0000-4000-8000-00000000000%d"%i,"app":a,"ruta":"","host":hst,"ip":ip,"puerto":p,"red":r,"u":u,"d":d,"inicio":"2026-12-01T18:5%d:00"%i}
 for i,(a,hst,ip,p,r,u,d) in enumerate([("chrome.exe","rr1---sn-ejemplo.googlevideo.com","203.0.113.13","443","udp",2.1e5,8.4e7),("chrome.exe","www.youtube.com","142.250.1.14","443","tcp",3.2e4,1.2e6),
 ("Spotify.exe","audio-ak-spotify-com.akamaized.net","203.0.113.50","443","tcp",1.1e4,6.3e6),("Discord.exe","gateway.discord.gg","162.159.135.234","443","tcp",4.0e4,2.2e5),("svchost.exe","20.190.160.20","20.190.160.20","443","tcp",3e3,9e3)])]
srv=[{"host":c["host"],"ips":[c["ip"]],"apps":[c["app"]],"u":c["u"]*7,"d":c["d"]*7,"t":"2026-12-01T18:59:%02d"%i} for i,c in enumerate(cons)]
exp={"abiertos":[{"proto":"TCP","dir":"0.0.0.0","puerto":135,"programa":"svchost"},{"proto":"TCP","dir":"0.0.0.0","puerto":445,"programa":"Sistema"},{"proto":"UDP","dir":"0.0.0.0","puerto":5353,"programa":"chrome"}],
 "entrantes":[],"cortafuegos":[{"perfil":"Domain","activo":True},{"perfil":"Private","activo":True},{"perfil":"Public","activo":True}],"tunel":True}
reg=[{"t":"2026-12-01T18:58:11","tipo":"seguridad","msg":"Petición rechazada: origen «http://ejemplo.com»"},{"t":"2026-01-01T12:00:00","tipo":"info","msg":"Conectado por Marca Modelo X · Operador 4G · LTE"},{"t":"2026-12-01T17:41:58","tipo":"info","msg":"Instalado y verificado: sing-box para Windows"}]
def ref(i,j,reg,ciu,prec,res): return {'id':i,'juego':j,'region':reg,'ciudad':ciu,'precision':prec,'candidatos':6,'resultado':res}
def res(est,med=None,mn=None,jit=None,per=None,pic=None,medido=None,metodo='ICMP',serie=None,vivo=False):
    return {'estado':est,'vivo':vivo,'medido':medido,'metodo':metodo,'desde':'celular','t':'20:58:10','serie':serie,'mediana':med,'min':mn,'jitter':jit,'perdida':per,'picos':pic,'muestras':8}
juegos={'medidoDesde':'el celular',
 'enVivo':[{'id':'vivo-203.0.113.12','juego':'Valorant','region':'Partida en curso','host':'203.0.113.12','puerto':'7100','resultado':res('sin respuesta',per=100)}],
 'referencias':[ref('control','Control','Internet','Cloudflare · Google','',res('listo',38.2,35.0,1.2,0,0,'1.1.1.1')),
   ref('lol-lan','League of Legends','LAN','Miami','estimado',res('en vivo',63.5,58.9,4.1,3,1,'104.160.159.251',serie=[61,62,-1,64,90,63,62,61,60,63,64,62],vivo=True)),
   ref('lol-las','League of Legends','LAS','Santiago','estimado',res('listo',118.2,110.0,2.0,0,0,'104.160.143.206')),
   ref('lol-na','League of Legends','NA','Chicago','estimado',res('midiendo')),
   ref('lol-br','League of Legends','BR','São Paulo','misma ciudad',res('listo',92.4,90.1,1.0,0,0,'dynamodb.sa-east-1.amazonaws.com','HTTPS')),
   ref('lol-euw','League of Legends','EUW','Ámsterdam','estimado',res('listo',182.6,176.1,12.3,12,2,'dynamodb.eu-central-1.amazonaws.com','HTTPS')),
   ref('lol-oce','League of Legends','OCE','Sídney','misma ciudad',res('sin respuesta',per=100)),
   ref('val-mia','Valorant','LATAM','Miami','estimado',res('listo',61.0,59.0,1.5,0,0,'104.160.151.148')),
   ref('val-mex','Valorant','LATAM','Ciudad de México','estimado',None)],
 'propios':[]}
AN={'protocolos':[{'proto':'quic','n':40,'activas':6,'u':2e6,'d':310e6},{'proto':'tls','n':220,'activas':18,'u':9e6,'d':120e6},{'proto':'stun','n':3,'activas':1,'u':1e6,'d':2e6},{'proto':'udp','n':5,'activas':0,'u':1e4,'d':2e4}],
 'conversaciones':[{'proto':'quic','ip':'172.217.1.1','puerto':'443','host':'rr1.googlevideo.com','apps':['chrome.exe'],'n':3,'u':1e6,'d':300e6,'desde':'2026-12-01T20:01:00','hasta':'2026-12-01T21:00:00'},{'proto':'tls','ip':'2001:db8:303:380b::2','puerto':'443','host':'almacen-de-ejemplo.blob.core.windows.net','apps':['chrome.exe','msedge.exe','NavegadorJuego.exe','msedgewebview2.exe'],'n':12,'u':2e5,'d':3e6,'desde':'2026-12-01T19:01:00','hasta':'2026-12-01T20:59:00'}],
 'extremos':[{'ip':'172.217.1.1','hosts':['rr1.googlevideo.com'],'apps':['chrome.exe'],'puertos':['443'],'protos':['quic'],'n':3,'u':1e6,'d':300e6,'hasta':'2026-12-01T21:00:00'}],
 'grafica':{'t':[],'apps':[{'app':n,'d':tot,'u':tot/10,'sd':[int(k*(300000+200000*math.sin(i/7+k))) for i in range(300)],'su':[int(k*20000) for i in range(300)]} for k,(n,tot) in enumerate([('Vuze.exe',9e7),('firefox.exe',3e7),('Discord.exe',2e6),('OneDrive.exe',1e6),('Spotify.exe',8e5),('svchost.exe',3e5),('claude.exe',2e5),('steam.exe',1e5)],1)]}}
DNS={'activo':True,'error':None,'lista':[{'t':'2026-12-01T21:00:01','app':'chrome.exe','nombre':'www.google.com','tipo':'A','estado':0,'ips':['142.250.1.4']},{'t':'2026-12-01T21:00:02','app':'Discord.exe','nombre':'noexiste.invalid','tipo':'AAAA','estado':9003,'ips':[]}]}
CAP={'estado':'grabando','desde':'2026-12-01T20:59:00','bytes':12_400_000,'carpeta':'D:\\x\\capturas','error':'','archivos':[{'nombre':'Captura 2026-12-01 20-30-00.pcapng','bytes':8_100_000,'t':'2026-12-01T20:31:00'}]}
import datetime
HOY=datetime.date.today()
HIST={'dias':[{'fecha':(HOY-datetime.timedelta(days=k)).isoformat(),'u':(20+k)*1e6,'d':(600+97*(k%5))*1e6,'cu':(5e6 if k%3==0 else 0),'cd':(300e6 if k%3==0 else 0),
  'top':[{'app':'chrome.exe' if k%2 else 'Vuze.exe','b':400e6}],'horas':k<2} for k in range(0,14) if k!=4],'cargando':0}
PEDIDOS=[]
APPS_AYER=[{'app':'Vuze.exe','ruta':'','u':9e5,'d':5.1e9,'activas':0,'bloqueada':False},{'app':'chrome.exe','ruta':'','u':1e6,'d':7e8,'activas':0,'bloqueada':False}]
def graf_hist(rango):
    if rango in ('7d','30d','todo'):
        t=[d['fecha'] for d in reversed(HIST['dias'])][-7 if rango=='7d' else -30:]
        return {'modo':'dia','t':t,'cargando':0,'apps':[{'app':n,'d':f*1e8,'u':f*1e7,'sd':[f*(1e8+3e7*math.sin(i)) for i in range(len(t))],'su':[f*1e7]*len(t)} for f,n in [(3,'Vuze.exe'),(2,'chrome.exe'),(1,'Discord.exe')]]}
    t=['%02d:00'%h for h in range(24)]
    return {'modo':'hora','fecha':HOY.isoformat() if rango=='hoy' else rango,'sinDetalle':False,'parcial':rango=='hoy','cargando':0,'t':t,
      'apps':[{'app':n,'d':f*1e8,'u':f*1e7,'sd':[f*(4e6+3e6*math.sin(i/3)) for i in range(24)],'su':[f*3e5]*24} for f,n in [(3,'Vuze.exe'),(2,'chrome.exe'),(1,'Discord.exe')]]}
RUTAS={'/api/historial':HIST,'/api/dns':DNS,'/api/captura':CAP,'/api/juegos':juegos,'/api/estado':estado,'/api/apps':apps,'/api/conexiones':cons,'/api/servidores':srv,'/api/expuesto':exp,'/api/registro':reg}
errores=[]
# Navegación 9l: seis secciones; Tráfico y Seguridad con fila de pestañas.
GRUPO={'panel':'panel','apps':'apps','conexiones':'trafico','servidores':'trafico','analisis':'trafico','juegos':'juegos','exposicion':'seguridad','reglas':'seguridad','registro':'seguridad','ajustes':'ajustes'}
def ir(pg, v):
    base=v.split(':')[0]; g=GRUPO[base]
    pg.click(f'.nav button[data-ir="{g}"]')
    if g in ('trafico','seguridad'):
        pg.click('#subnav button[data-v="%s"]' % (v if ':' in v or base!='analisis' else 'analisis:grafica'))
def manejar(route, request):
    from urllib.parse import urlparse
    u=urlparse(request.url); p=u.path
    if p in ('/','/app.js','/app.css') or p.startswith('/vistas/'):
        f={'/':'index.html','/app.js':'app.js','/app.css':'app.css'}.get(p, p[1:])
        ct={'/':'text/html; charset=utf-8','/app.js':'text/javascript; charset=utf-8','/app.css':'text/css; charset=utf-8'}.get(p, 'text/javascript; charset=utf-8')
        return route.fulfill(status=200, body=open(f'{UI}/{f}','rb').read(), headers={'content-type':ct,'content-security-policy':CSP})
    if request.headers.get('authorization','')!='Bearer '+'A'*43: return route.fulfill(status=401, body='{}', headers={'content-type':'application/json'})
    from urllib.parse import parse_qs
    qs=parse_qs(u.query); rango=qs.get('rango',[''])[0]
    if p in ('/api/apps','/api/servidores','/api/analisis'): PEDIDOS.append(p.split('/')[-1]+'='+rango+('/'+qs.get('vista',[''])[0] if p=='/api/analisis' else ''))
    if p=='/api/analisis':
        v=qs.get('vista',['protocolos'])[0]
        if v=='grafica': body=AN['grafica'] if rango in ('','vivo') else graf_hist(rango)
        else: body={'lista':AN.get(v,AN['protocolos']),'cargando':0}
        return route.fulfill(status=200, body=json.dumps(body), headers={'content-type':'application/json'})
    if p=='/api/apps': return route.fulfill(status=200, body=json.dumps({'lista':apps if rango in ('hoy','sesion','7d','30d','todo') else APPS_AYER,'cargando':0}), headers={'content-type':'application/json'})
    if p=='/api/servidores': return route.fulfill(status=200, body=json.dumps({'lista':srv,'cargando':3 if rango=='todo' else 0}), headers={'content-type':'application/json'})
    if p in RUTAS: return route.fulfill(status=200, body=json.dumps(RUTAS[p]), headers={'content-type':'application/json'})
    return route.fulfill(status=200, body='{"ok":true}', headers={'content-type':'application/json'})
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1320,'height':860})
    pg.on('console', lambda m: errores.append(m.type+': '+m.text) if m.type in ('error','warning') else None)
    pg.on('pageerror', lambda e: errores.append('pageerror: '+str(e)))
    pg.add_init_script("window.__msgs=[];window.chrome=window.chrome||{};window.chrome.webview={postMessage:(m)=>window.__msgs.push(m)};")
    pg.route('http://127.0.0.1:47800/**', manejar)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43)
    pg.wait_for_timeout(1800)
    print('URL tras cargar:', pg.url)
    pg.screenshot(path='01-panel.png', full_page=True)
    estado.update({'fase':'detenido','quiere':False,'modo':'monitor','red':'CASA-5G · Wi-Fi','mensaje':'Datos del celular apagados','celSesion':{'u':0,'d':0}})
    pg.wait_for_timeout(1500); pg.screenshot(path='01b-panel-monitor.png')
    estado.update({'fase':'conectado','quiere':True,'modo':'celular','red':'Datos del celular por USB','celSesion':{'u':48_300_000,'d':1_243_000_000}})
    for v,n in [('apps','02-apps'),('conexiones','03-conexiones'),('servidores','04-servidores'),('exposicion','05-exposicion'),('registro','06-registro'),('ajustes','07-ajustes')]:
        ir(pg,v); pg.wait_for_timeout(900); pg.screenshot(path=n+'.png')
    ir(pg,'ajustes'); pg.click('#aj-tema button[data-v="claro"]'); ir(pg,'panel'); pg.wait_for_timeout(900); pg.screenshot(path='08-panel-claro.png')
    # XSS: nombre de host malicioso no debe ejecutarse
    cons.append({"id":"x","app":"<img src=x onerror=alert(1)>","ruta":"","host":"<script>alert(2)</script>","ip":"1.1.1.1","puerto":"80","red":"tcp","u":1,"d":1,"inicio":""})
    ir(pg,'conexiones'); pg.wait_for_timeout(1500)
    print('XSS como texto:', pg.locator('td', has_text='<script>alert(2)</script>').count()>0, '| img inyectada:', pg.locator('#con-tabla img').count())
    ir(pg,'ajustes'); pg.wait_for_timeout(500); pg.screenshot(path='09-ajustes-app.png')
    print('acceso directo visible:', pg.locator('#aj-acceso-fila').is_visible())
    pg.click('#aj-acceso'); pg.click('#aj-salir'); pg.click('#aj-salir'); pg.wait_for_timeout(400)
    print('mensajes a la ventana:', pg.evaluate('window.__msgs'))
    pg.click('#aj-tema button[data-v="oscuro"]') if pg.locator('#aj-tema').is_visible() else None
        # Columnas: ordenar por Total, invertir, mover y recordar
    ir(pg,'apps'); pg.wait_for_timeout(900)
    cab=lambda tb: pg.eval_on_selector(f'#{tb}', "t=>[...t.closest('table').tHead.rows[0].cells].map(c=>c.textContent)")
    col1=lambda: pg.eval_on_selector_all('#apps-tabla tr', "rs=>rs.map(r=>r.cells[0].textContent.split('C:')[0])")
    pg.click('xpath=//th[normalize-space()="Total"]'); pg.wait_for_timeout(300); print('Total asc :', col1()[:3])
    pg.click('xpath=//th[normalize-space()="Total"]'); pg.wait_for_timeout(300); print('Total desc:', col1()[:3])
    pg.wait_for_timeout(2300); print('tras repintar sigue desc:', col1()[:3])
    pg.drag_and_drop('xpath=//th[normalize-space()="Total"]', 'xpath=//th[normalize-space()="Aplicación"]'); pg.wait_for_timeout(300)
    print('Encabezados tras mover:', cab('apps-tabla'))
    print('Primera fila tras mover:', pg.eval_on_selector('#apps-tabla tr', "r=>[...r.cells].map(c=>c.textContent.slice(0,12))"))
    pg.reload(); pg.wait_for_timeout(1500); ir(pg,'apps'); pg.wait_for_timeout(900)
    print('Tras recargar:', cab('apps-tabla'), '| aria-sort Total:', pg.get_attribute('xpath=//th[normalize-space()="Total"]','aria-sort'))
    ir(pg,'juegos'); pg.wait_for_timeout(1300); pg.screenshot(path='11-juegos.png', full_page=True)
    pg.click('xpath=(//tbody[@id="j-lol"]/ancestor::table//th[normalize-space()="Mediana"])'); pg.wait_for_timeout(300)
    print('LoL por mediana:', pg.eval_on_selector_all('#j-lol tr', "rs=>rs.map(r=>r.cells[0].textContent)"))
    print('Control:', pg.text_content('#j-control'))
    print('chispas:', pg.locator('svg.chispa').count(), 'perdidas rojas:', pg.locator('circle.chispa-p').count())
    ir(pg,'ajustes'); pg.click('#aj-columnas'); ir(pg,'apps'); pg.wait_for_timeout(900)
    print('Tras restablecer:', cab('apps-tabla'))
    ir(pg,'conexiones'); pg.wait_for_timeout(900); print('Conexiones cab:', cab('con-tabla'))
    ir(pg,'analisis'); pg.wait_for_timeout(1500); pg.screenshot(path='12-grafica.png')
    pg.click('#an-selector summary'); pg.wait_for_timeout(300); pg.click('xpath=//label[contains(@class,"opcion")][.//span[text()="Todo el tráfico"]]'); pg.wait_for_timeout(400)
    pg.click('#an-medida button[data-v="d"]'); pg.wait_for_timeout(400); pg.screenshot(path='12b-grafica-selector.png', full_page=True)
    print('series visibles:', pg.locator('#an-leyenda .item').count(), '| guardado:', pg.evaluate("localStorage.getItem('tl-grafica')"))
    for v in ['protocolos','conversaciones','dns','captura']:
        ir(pg,'analisis:'+v); pg.wait_for_timeout(900); pg.screenshot(path=f'13-{v}.png')
    print('DNS filas:', pg.locator('#an-dns tr').count(), '| captura:', pg.text_content('#cap-estado'), '| detener activo:', pg.is_enabled('#cap-detener'))
    # Auditoría: foco en el selector, aria de la gráfica, Alt+flechas, aviso con cierre y estados del aviso de actualización
    ir(pg,'analisis:grafica'); pg.wait_for_timeout(600)
    if not pg.locator('#an-selector[open]').count(): pg.click('#an-selector summary')
    pg.focus('#an-sel-lista input >> nth=1'); pg.keyboard.press('Space'); pg.wait_for_timeout(2600)
    print('foco sigue en la lista:', pg.evaluate("document.activeElement && document.activeElement.closest('#an-sel-lista') !== null"), '| aria gráfica:', (pg.get_attribute('#an-canvas','aria-label') or '')[:60])
    ir(pg,'apps'); pg.wait_for_timeout(700)
    pg.focus('xpath=//th[normalize-space()="Total"]'); pg.keyboard.press('Alt+ArrowLeft'); pg.wait_for_timeout(300)
    print('Alt+Izq mueve Total:', cab('apps-tabla'), '| foco en Total:', pg.evaluate("document.activeElement.textContent.trim()"))
    estado['actualizacion']=[{'archivo':'ui\\app.js','bytes':1000,'t':'2026-12-01T22:00:00'}]; pg.wait_for_timeout(1300)
    print('aviso act:', pg.text_content('#actualiza-texto'), '| botón:', pg.text_content('#actualiza-btn'), pg.is_visible('#actualiza-btn'))
    estado['confirmando']=True; pg.wait_for_timeout(1300)
    print('confirmando:', pg.text_content('#actualiza-texto'), '| botón visible:', pg.is_visible('#actualiza-btn'))
    estado.update({'confirmando':False,'actualizacion':[],'reabrir':True}); pg.wait_for_timeout(1300)
    print('reabrir:', pg.text_content('#actualiza-texto')[:70], '| botón visible:', pg.is_visible('#actualiza-btn'))
    estado['reabrir']=False; pg.wait_for_timeout(1300); print('sin nada, aviso oculto:', pg.is_hidden('#actualiza'))
    pg.evaluate("document.getElementById('aviso-texto').textContent='prueba'; document.getElementById('aviso').hidden=false")
    pg.click('#aviso-cerrar'); print('aviso cerrado:', pg.is_hidden('#aviso'), '| role:', pg.get_attribute('#aviso','role'))
    # Historial
    ir(pg,'panel'); pg.wait_for_timeout(1200)
    print('barras historial:', pg.locator('#p-hist button').count(), '| resumen:', pg.text_content('#p-hist-resumen'))
    print('fechas eje:', pg.text_content('#p-hist-fechas'))
    pg.click('#p-hist button >> nth=-2'); pg.wait_for_timeout(900)
    print('top tras clic en ayer:', pg.text_content('#p-top-titulo'), '| primera app:', pg.text_content('#p-top .top-app >> nth=0'))
    print('barra marcada:', pg.get_attribute('#p-hist button >> nth=-2','aria-pressed'), '| select del top:', pg.eval_on_selector('#p-top-periodo select','s=>s.value'))
    pg.screenshot(path='14-panel-historial.png', full_page=True)
    ir(pg,'apps'); pg.wait_for_timeout(700)
    pg.click('#apps-periodo button[data-v="ayer"]'); pg.wait_for_timeout(700)
    print('apps ayer:', pg.eval_on_selector_all('#apps-tabla tr', "rs=>rs.map(r=>r.textContent.slice(0,30))"))
    dias=pg.eval_on_selector_all('#apps-periodo option', "os=>os.map(o=>o.value+'|'+o.textContent)")
    print('opciones de día:', len(dias), dias[:3])
    pg.select_option('#apps-periodo select', dias[3].split('|')[0]); pg.wait_for_timeout(700)
    print('botón marcado tras elegir día:', pg.eval_on_selector_all('#apps-periodo button[aria-pressed="true"]', "b=>b.map(x=>x.dataset.v)"), '| select activo:', pg.eval_on_selector('#apps-periodo select','s=>s.className'))
    pg.screenshot(path='15-apps-dia.png')
    ir(pg,'servidores'); pg.wait_for_timeout(500); pg.click('#srv-periodo button[data-v="todo"]'); pg.wait_for_timeout(800)
    print('servidores todo (cargando):', pg.text_content('#srv-cuenta'))
    ir(pg,'analisis'); pg.wait_for_timeout(500); ir(pg,'analisis:grafica'); pg.wait_for_timeout(500)
    pg.click('#an-modo button[data-v="periodo"]'); pg.wait_for_timeout(900)
    print('gráfica hoy:', pg.text_content('#an-graf-titulo'), '| nota:', pg.text_content('#an-graf-nota'))
    pg.screenshot(path='16-grafica-hora.png')
    pg.click('#an-periodo button[data-v="7d"]'); pg.wait_for_timeout(900)
    print('gráfica 7d:', pg.text_content('#an-graf-titulo'), '| nota oculta:', pg.is_hidden('#an-graf-nota'))
    pg.screenshot(path='17-grafica-dias.png')
    pg.click('#an-modo button[data-v="vivo"]'); pg.wait_for_timeout(700); print('vivo:', pg.text_content('#an-graf-titulo'), '| periodo atenuado:', 'inactivo' in pg.get_attribute('#an-periodo','class'))
    ir(pg,'analisis:protocolos'); pg.wait_for_timeout(500); pg.click('#an-periodo button[data-v="30d"]'); pg.wait_for_timeout(800)
    print('protocolos 30d filas:', pg.locator('#an-protos tr').count(), '| dns oculta periodo:', end=' ')
    ir(pg,'analisis:dns'); pg.wait_for_timeout(400); print(pg.is_hidden('#an-periodo'))
    print('pedidos:', sorted(set(PEDIDOS)))
    b.close()
print('ERRORES:', errores or 'ninguno')
