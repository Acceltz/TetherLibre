import json
from urllib.parse import urlparse, parse_qs
from playwright.sync_api import sync_playwright
fuente=open('prueba_cols.py',encoding='utf-8').read()
exec(fuente[:fuente.index('def manejar')])
CAPS='/home/claude/prueba/capturas/'
CAPX={'estado':'apagada','desde':None,'bytes':0,'carpeta':'D:\\x','error':'','archivos':[{'nombre':'Captura 2026-01-01 12-00-00.pcapng','bytes':35000,'t':'2026-01-01T12:00:10'},{'nombre':'Captura 2026-01-01 11-00-00.pcapng','bytes':21000000,'t':'2026-01-01T11:00:10'}]}
for s_ in srv: s_.update({'puertos':['443'],'protos':['tls'],'n':3})
REG=[{'t':'2026-12-02T02:%02d:00'%(i%60),'tipo':['info','error','aviso','seguridad'][i%4],'msg':'evento %d'%i} for i in range(1200)][::-1]
EXP={'abiertos':[{'proto':'TCP','dir':'todas las redes','puerto':445,'programa':'Sistema','que':'SMB: compartir archivos e impresoras de Windows','nivel':'revisar','consejo':'Si no compartes carpetas…'},
 {'proto':'TCP','dir':'todas las redes','puerto':3389,'programa':'svchost','que':'Escritorio remoto','nivel':'riesgo','consejo':'Apágalo'},
 {'proto':'UDP','dir':'todas las redes','puerto':5353,'programa':'svchost','que':'mDNS','nivel':'normal','consejo':''}],
 'entrantes':[],'cortafuegos':[{'perfil':'Private','activo':True}],'tunel':False,'salida':[{'programa':'sing-box','n':80},{'programa':'brave','n':10}],'salidaTotal':90,'internosTunel':1,'rango':'49152-65535'}
SEG={'estado':'lista','resultado':{'t':'2026-12-02T02:50:00','periodo':'últimos 30 días','resumen':'Ningún destino aparece en las listas de malware. 2 puntos para revisar.',
 'listas':[{'nombre':'Feodo Tracker (servidores de control de botnets)','entradas':3,'actualizada':'2026-12-02 02:49','error':''},{'nombre':'URLhaus (dominios que reparten malware)','entradas':0,'actualizada':'','error':'(403) Prohibido'}],
 'destinos':[],'senales':[{'app':'xmrig.exe','destino':'pool.x (5.6.7.8:3333)','motivo':'Conexión típica de minería de criptomonedas','nivel':'revisar'}],
 'programas':[{'app':'raro.exe','ruta':'C:\\Users\\x\\Downloads\\raro.exe','firma':'NotSigned','editor':'','mb':2.5,'nivel':'revisar','motivos':['sin firma digital','se ejecutó desde Descargas o una carpeta pública']},
  {'app':'chrome.exe','ruta':'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe','firma':'Valid','editor':'Google LLC','mb':900,'nivel':'normal','motivos':[]}]}}
PED=[]
def manejar(route, request):
    u=urlparse(request.url); p=u.path; qs=parse_qs(u.query)
    if p in ('/','/app.js','/app.css'):
        f={'/':'index.html','/app.js':'app.js','/app.css':'app.css'}[p]
        ct={'/':'text/html; charset=utf-8','/app.js':'text/javascript; charset=utf-8','/app.css':'text/css; charset=utf-8'}[p]
        return route.fulfill(status=200, body=open(f'{UI}/{f}','rb').read(), headers={'content-type':ct,'content-security-policy':CSP})
    J=lambda o: route.fulfill(status=200, body=json.dumps(o), headers={'content-type':'application/json'})
    if p=='/api/servidores':
        app=qs.get('app',[''])[0]; PED.append('srv app='+app)
        l=[x for x in srv if not app or app in x['apps']]
        return J({'lista':l,'cargando':0,'aproximado':False,'total':len(l)})
    if p=='/api/apps': return J({'lista':apps,'cargando':0})
    if p=='/api/registro':
        t=qs.get('tipo',[''])[0]; q=qs.get('q',[''])[0].lower(); d=int(qs.get('desde',['0'])[0]); PED.append('reg tipo=%s q=%s desde=%d'%(t,q,d))
        l=[e for e in REG if (not t or e['tipo']==t) and (not q or q in e['msg'].lower())]
        return J({'lista':l[d:d+500],'total':len(l),'desde':d,'primero':'2026-11-30T10:00:00'})
    if p=='/api/expuesto': return J(EXP)
    if p=='/api/seguridad': return J(SEG)
    if p=='/api/captura': return J(CAPX)
    if p=='/api/captura/archivo':
        n=qs.get('n',[''])[0]; return route.fulfill(status=200, body=open(CAPS+n,'rb').read(), headers={'content-type':'application/octet-stream'})
    if p in RUTAS: return J(RUTAS[p])
    return J({'ok':True})
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1400,'height':900})
    pg.on('pageerror', lambda e: err.append(str(e)))
    pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.route('http://127.0.0.1:47800/**', manejar)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1500)
    # Servidores
    pg.click('.nav button[data-ir="servidores"]'); pg.wait_for_timeout(1200)
    print('srv opciones:', pg.eval_on_selector_all('#srv-app option', 'o=>o.map(x=>x.value)')[:5], '| cuenta:', pg.text_content('#srv-cuenta'))
    pg.select_option('#srv-app', 'chrome.exe'); pg.wait_for_timeout(1000)
    print('srv con app:', pg.text_content('#srv-cuenta'), '| filas', pg.eval_on_selector_all('#srv-tabla tr','r=>r.length'))
    pg.screenshot(path='/tmp/9h-servidores.png')
    # Conexiones
    pg.click('.nav button[data-ir="conexiones"]'); pg.wait_for_timeout(1000)
    pg.click('#con-vista button[data-v="grupos"]'); pg.wait_for_timeout(400)
    print('con grupos:', pg.text_content('#con-cuenta'), pg.eval_on_selector_all('#con-tabla tr td:first-child','t=>t.map(x=>x.textContent)')[:4])
    pg.screenshot(path='/tmp/9h-conexiones-grupos.png')
    pg.click('#con-tabla tr:first-child button'); pg.wait_for_timeout(400)
    print('con ver app:', pg.text_content('#con-cuenta'))
    # Registro
    pg.click('.nav button[data-ir="registro"]'); pg.wait_for_timeout(1200)
    print('reg:', pg.text_content('#reg-cuenta'), '| mas:', pg.text_content('#reg-mas'))
    pg.click('#reg-mas button'); pg.wait_for_timeout(600); print('reg tras más:', pg.eval_on_selector_all('#reg-lista .ev','e=>e.length'))
    pg.click('#reg-filtro button[data-v="error"]'); pg.wait_for_timeout(600); print('reg errores:', pg.text_content('#reg-cuenta'))
    pg.fill('#reg-buscar','evento 11'); pg.wait_for_timeout(900); print('reg busca:', pg.text_content('#reg-cuenta'))
    pg.screenshot(path='/tmp/9h-registro.png')
    # Exposición
    pg.click('.nav button[data-ir="exposicion"]'); pg.wait_for_timeout(1300)
    pg.screenshot(path='/tmp/9h-exposicion.png', full_page=True)
    print('exp resumen:', pg.text_content('#x-rev-resumen'))
    # Juegos
    pg.click('.nav button[data-ir="juegos"]'); pg.wait_for_timeout(900)
    print('fortnite filas:', pg.eval_on_selector_all('#j-fn tr','r=>r.length'))
    # Visor
    pg.click('.nav button[data-ir="analisis"]'); pg.wait_for_timeout(600); pg.click('#an-sub button[data-v="captura"]'); pg.wait_for_timeout(1200)
    pg.click('#cap-lista tr:nth-child(2) button'); pg.wait_for_timeout(5000)
    print('visor grande:', pg.text_content('#cap-v-cuenta'))
    pg.click('#cap-lista tr:nth-child(1) button'); pg.wait_for_timeout(1500)
    print('visor chico:', pg.text_content('#cap-v-cuenta'))
    print('protos:', sorted(set(pg.eval_on_selector_all('#cap-v-tabla tr td:nth-child(5)','t=>t.map(x=>x.textContent)'))))
    pg.click('#cap-v-tabla tr:nth-child(3)'); pg.wait_for_timeout(300)
    pg.locator('#cap-visor').screenshot(path='/tmp/9h-visor.png')
    pg.fill('#cap-v-filtro','dns'); pg.wait_for_timeout(500); print('visor dns:', pg.text_content('#cap-v-cuenta'), pg.eval_on_selector_all('#cap-v-tabla tr td:nth-child(7)','t=>t.map(x=>x.textContent)')[:3])
    pg.fill('#cap-v-filtro','tls'); pg.wait_for_timeout(500); print('visor tls:', pg.eval_on_selector_all('#cap-v-tabla tr td:nth-child(7)','t=>t.map(x=>x.textContent)')[:4])
    print('pedidos:', PED[:3], PED[-3:])
    print('errores:', err)
    b.close()
