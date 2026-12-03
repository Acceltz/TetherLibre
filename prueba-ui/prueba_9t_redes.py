# Prioridad del juego en el panel: Modo juego (datos, gráfica de ping, quién usa la red), Juegos, Ajustes y Acciones.
import json
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9i.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
c=open('prueba_cols.py',encoding='utf-8').read(); exec(c[c.index('GRUPO={'):c.index('def manejar(route, request):')])
serie=[41,40,43,42,40,-1,45,88,120,96,60,44,42,41,40,43,42,41,40,40]
estado['prioridad']={'disponible':True,'encendida':True,'activa':True,'error':'','juego':'MiJuego','app':'MiJuego.exe','ip':'45.7.8.9','porModo':False,'desde':'2026-12-02T21:00:00',
  'manual':False,'limD':1950000,'limU':650000,'usoD':1800000,'usoU':20000,'conexiones':14,'base':40,'actual':41,'recortes':1,'ahorro':'encendido','serie':serie,'medido':'1.1.1.1',
  'capacidad':{'d':4000000,'u':1000000},'top':[{'app':'steam.exe','d':1700000,'u':12000},{'app':'MiJuego.exe','d':9000,'u':7000},{'app':'chrome.exe','d':80000,'u':4000}]}
estado['ajustes'].update({'prioridad':True,'prioAhorro':True,'prioManual':{'d':0,'u':0},'juegos':['Raro.exe'],'capacidad':{'d':4000000,'u':1000000}})
estado['modo']='celular'
estado['dosRedes']={'encendida':True,'disponible':True,'activa':True,'segunda':{'nombre':'Wi-Fi','tipo':'Wi-Fi','red':'CASA-5G'},'juego':'wifi','masivo':'celular','descarga':'wifi','congelada':True,'failover':False,'elegida':True,
  'celular':{'n':20,'mediana':75,'p95':130,'jitter':40.0,'perdida':0,'puntaje':210.0,'caida':False},'wifi':{'n':20,'mediana':31,'p95':34,'jitter':2.9,'perdida':0,'puntaje':39.8,'caida':False},
  'capWifi':{'d':2500000,'u':600000},'tope':100,'topeActivo':True,'reguladoWifi':False,'modo':'separar','capCelular':{'d':1400000,'u':80000},'error':'','limite':False}
estado['ajustes']['dosRedes']=True; estado['ajustes']['topeDescargas']=100
POST=[]
def manejar9(route, request):
    if request.method=='POST' and urlparse(request.url).path in ('/api/ajustes','/api/accion'): POST.append(request.post_data)
    return manejar2(route, request)
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':900})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.add_init_script("window.__msgs=[];window.chrome=window.chrome||{};window.chrome.webview={postMessage:(m)=>window.__msgs.push(m)};")
    pg.route('http://127.0.0.1:47800/**', manejar9)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1500)
    pg.click('#btn-juego'); pg.wait_for_timeout(2000)
    print('ping:', pg.text_content('#jg-ping-t'), '|', pg.text_content('#jg-ping'), '|', pg.text_content('#jg-ping-d'), '| jitter', pg.text_content('#jg-jitter'), '| pérdida', pg.text_content('#jg-perdida'))
    print('prioridad:', pg.eval_on_selector_all('#jg-prio .dato','d=>d.map(x=>x.innerText.replace(/\\n/g,": "))'))
    print('redes (modo juego):', pg.eval_on_selector_all('#jg-redes .dato','d=>d.map(x=>x.innerText.replace(/\\n/g,": "))'))
    print('quién usa:', pg.eval_on_selector_all('#jg-top .dato','d=>d.map(x=>x.innerText.replace(/\\n/g,": "))'))
    print('gráfica con trazo:', pg.evaluate("(()=>{const c=document.getElementById('jg-prio-graf');const d=c.getContext('2d').getImageData(0,0,c.width,c.height).data;let n=0;for(let i=3;i<d.length;i+=4)if(d[i])n++;return c.width+'x'+c.height+' px pintados '+n})()"))
    pg.screenshot(path='/tmp/9t-juego.png', full_page=True)
    pg.click('#btn-juego'); pg.wait_for_timeout(800)
    estado['prioridad'].update({'activa':False})
    ir(pg,'juegos'); pg.wait_for_timeout(1200)
    print('redes (juegos):', pg.eval_on_selector_all('#j-redes .dato','d=>d.map(x=>x.innerText.replace(/\\n/g,": "))')[:2])
    print('juegos:', pg.eval_on_selector_all('#j-prio .dato','d=>d.map(x=>x.innerText.replace(/\\n/g,": "))'))
    ir(pg,'ajustes'); pg.wait_for_timeout(1200)
    print('tope:', pg.input_value('#aj-tope')); pg.fill('#aj-tope','80'); pg.click('#aj-tope-guardar'); pg.wait_for_timeout(400)
    pg.click('#aj-dos'); pg.wait_for_timeout(400)
    print('ajustes:', pg.get_attribute('#aj-dos','aria-checked'), pg.get_attribute('#aj-prio','aria-checked'), pg.get_attribute('#aj-prio-ahorro','aria-checked'), '|', pg.text_content('#aj-prio-nota'))
    pg.fill('#aj-prio-d','8'); pg.click('#aj-prio-guardar'); pg.wait_for_timeout(500); pg.click('#aj-prio-ahorro'); pg.wait_for_timeout(500)
    pg.locator('#aj-prio').locator('xpath=../..').screenshot(path='/tmp/9o-ajustes.png')
    ir(pg,'apps'); pg.wait_for_timeout(1200)
    pg.locator('#apps-tabla button[aria-haspopup=menu]').first.click(); pg.wait_for_timeout(500)
    print('acciones:', [t for t in pg.eval_on_selector_all('.menu .menu-it','b=>b.map(x=>x.textContent)') if 'juego' in t.lower()])
    print('POST:', POST)
    print('errores:', err)
    b.close()
