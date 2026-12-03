import json, math, random, sys
from playwright.sync_api import sync_playwright
UI='/home/claude/kit/TetherLibre/ui'
CSP="default-src 'none'; script-src 'self'; style-src 'self'; font-src data:; img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'"
random.seed(3)
serieD=[int(400000+300000*math.sin(i/9)+random.random()*200000) for i in range(120)]
serieU=[int(40000+20000*math.sin(i/7)+random.random()*15000) for i in range(120)]
estado={"fase":"conectado","mensaje":"Conectado","quiere":True,"desde":"2026-01-01T12:00:00","celular":{"marca":"Marca","modelo":"Modelo X","android":"14","abi":"arm64-v8a","operador":"Operador","red":"4G · LTE","bateria":76,"temperatura":33.4,"cargando":True},
 "velocidad":{"u":serieU[-1],"d":serieD[-1]},"serieU":serieU,"serieD":serieD,"sesion":{"u":48_300_000,"d":1_243_000_000},"hoy":{"u":61_000_000,"d":1_802_000_000},"conexiones":37,
 "ajustes":{"discreto":True,"dns":"cloudflare","bloqueadas":["OneDrive.exe"],"monitoreo":True},"modo":"celular","red":"Datos del celular por USB","celSesion":{"u":48_300_000,"d":1_243_000_000},"hoyCel":{"u":52_000_000,"d":1_400_000_000},"version":"1.14.7",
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
juegos={'medidoDesde':'el celular','enVivo':[{'id':'vivo-203.0.113.12','juego':'Valorant','region':'Partida en curso','host':'203.0.113.12','puerto':'7100','resultado':{'estado':'listo','prom':78.4,'min':71.2,'max':92.0,'perdida':0,'desde':'celular','t':'20:21:05'}}],
 'referencias':[{'id':'lol-lan','juego':'League of Legends','region':'LAN · Miami','host':'104.160.136.3','resultado':{'estado':'listo','prom':63.5,'min':58.9,'max':70.4,'perdida':0,'desde':'celular','t':'20:20:58'}},{'id':'lol-na','juego':'League of Legends','region':'NA · Chicago','host':'104.160.131.3','resultado':{'estado':'listo','prom':118.2,'min':110.0,'max':131.7,'perdida':0,'desde':'celular','t':'20:20:58'}},{'id':'lol-br','juego':'League of Legends','region':'BR · São Paulo','host':'104.160.152.3','resultado':{'estado':'midiendo'}},{'id':'lol-euw','juego':'League of Legends','region':'EUW · Ámsterdam','host':'104.160.141.3','resultado':{'estado':'listo','prom':182.6,'min':176.1,'max':190.3,'perdida':20,'desde':'celular','t':'20:20:59'}},{'id':'lol-eune','juego':'League of Legends','region':'EUNE · Fráncfort','host':'104.160.142.3','resultado':None},{'id':'lol-oce','juego':'League of Legends','region':'OCE · Sídney','host':'104.160.156.1','resultado':{'estado':'sin respuesta','perdida':100,'t':'20:21:00','desde':'celular'}}],'propios':[]}
RUTAS={'/api/juegos':juegos,'/api/estado':estado,'/api/apps':apps,'/api/conexiones':cons,'/api/servidores':srv,'/api/expuesto':exp,'/api/registro':reg}
errores=[]
def manejar(route, request):
    from urllib.parse import urlparse
    u=urlparse(request.url); p=u.path
    if p in ('/','/app.js','/app.css') or p.startswith('/vistas/'):
        f={'/':'index.html','/app.js':'app.js','/app.css':'app.css'}.get(p, p[1:])
        ct={'/':'text/html; charset=utf-8','/app.js':'text/javascript; charset=utf-8','/app.css':'text/css; charset=utf-8'}.get(p, 'text/javascript; charset=utf-8')
        return route.fulfill(status=200, body=open(f'{UI}/{f}','rb').read(), headers={'content-type':ct,'content-security-policy':CSP})
    if request.headers.get('authorization','')!='Bearer '+'A'*43: return route.fulfill(status=401, body='{}', headers={'content-type':'application/json'})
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
    pg.screenshot(path='01-panel.png')
    estado.update({'fase':'detenido','quiere':False,'modo':'monitor','red':'CASA-5G · Wi-Fi','mensaje':'Datos del celular apagados','celSesion':{'u':0,'d':0}})
    pg.wait_for_timeout(1500); pg.screenshot(path='01b-panel-monitor.png')
    estado.update({'fase':'conectado','quiere':True,'modo':'celular','red':'Datos del celular por USB','celSesion':{'u':48_300_000,'d':1_243_000_000}})
    for v,n in [('apps','02-apps'),('conexiones','03-conexiones'),('servidores','04-servidores'),('exposicion','05-exposicion'),('registro','06-registro'),('ajustes','07-ajustes')]:
        pg.click(f'.nav button[data-ir="{v}"]'); pg.wait_for_timeout(900); pg.screenshot(path=n+'.png')
    pg.click('.nav button[data-ir="ajustes"]'); pg.click('#aj-tema button[data-v="claro"]'); pg.click('.nav button[data-ir="panel"]'); pg.wait_for_timeout(900); pg.screenshot(path='08-panel-claro.png')
    # XSS: nombre de host malicioso no debe ejecutarse
    cons.append({"id":"x","app":"<img src=x onerror=alert(1)>","ruta":"","host":"<script>alert(2)</script>","ip":"1.1.1.1","puerto":"80","red":"tcp","u":1,"d":1,"inicio":""})
    pg.click('.nav button[data-ir="conexiones"]'); pg.wait_for_timeout(1500)
    print('XSS como texto:', pg.locator('td', has_text='<script>alert(2)</script>').count()>0, '| img inyectada:', pg.locator('#con-tabla img').count())
    pg.click('.nav button[data-ir="ajustes"]'); pg.wait_for_timeout(500); pg.screenshot(path='09-ajustes-app.png')
    print('acceso directo visible:', pg.locator('#aj-acceso-fila').is_visible())
    pg.click('#aj-acceso'); pg.click('#aj-salir'); pg.click('#aj-salir'); pg.wait_for_timeout(400)
    print('mensajes a la ventana:', pg.evaluate('window.__msgs'))
    pg.click('#aj-tema button[data-v="oscuro"]') if pg.locator('#aj-tema').is_visible() else None
    pg.click('.nav button[data-ir="juegos"]'); pg.wait_for_timeout(1200); pg.screenshot(path='10-juegos.png')
    b.close()
print('ERRORES:', errores or 'ninguno')
