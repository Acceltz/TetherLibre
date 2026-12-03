# Sin el módulo prioridad: el estado no trae «prioridad» ni «dosRedes». Modo juego y Juegos lo dicen en sus cuadros; en
# Ajustes las opciones de dos redes y prioridad quedan apagadas, se dice por qué y un clic no manda nada. Con el módulo,
# todo como antes.
import json
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
fuente=open('prueba_9i.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
c=open('prueba_cols.py',encoding='utf-8').read(); exec(c[c.index('GRUPO={'):c.index('def manejar(route, request):')])
estado.pop('prioridad', None); estado.pop('dosRedes', None)
estado['ajustes'].update({'prioridad':True,'prioAhorro':True,'prioManual':{'d':3,'u':0},'dosRedes':True,'capacidad':{'d':4000000,'u':1000000}})
POST=[]
def manejar12(route, request):
    if request.method=='POST' and urlparse(request.url).path=='/api/ajustes':
        POST.append(json.loads(request.post_data)); return route.fulfill(status=200, body='{"ok":true}', headers={'content-type':'application/json'})
    return manejar2(route, request)
IDS=['#aj-tope','#aj-tope-guardar','#aj-prio-ahorro','#aj-prio-d','#aj-prio-u','#aj-prio-guardar']
txt=lambda pg, s: ' | '.join(pg.eval_on_selector_all(s+' > *','d=>d.map(x=>x.innerText.replace(/\\n/g,": "))'))
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1366,'height':900})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.add_init_script("window.__msgs=[];window.chrome=window.chrome||{};window.chrome.webview={postMessage:(m)=>window.__msgs.push(m)};")
    pg.route('http://127.0.0.1:47800/**', manejar12)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1500)
    pg.click('#btn-juego'); pg.wait_for_timeout(2000)
    t1, t2, t3 = txt(pg,'#jg-prio'), txt(pg,'#jg-redes'), txt(pg,'#jg-top')
    print('modo juego, prioridad, redes y quién usa la red dicen que no se cargó:', 'OK' if all('no se cargó' in x for x in (t1,t2,t3)) and pg.locator('#jg-prio .mal-t').count()==1 else 'FALLA', '|', t1, '|', t2, '|', t3)
    print('modo juego, lo demás sigue:', 'OK' if pg.locator('#jg-estado .dato').count()>=4 else 'FALLA')
    pg.click('#btn-juego'); pg.wait_for_timeout(800)
    ir(pg,'juegos'); pg.wait_for_timeout(1500)
    t1, t2 = txt(pg,'#j-prio'), txt(pg,'#j-redes')
    print('juegos, prioridad y dos redes dicen que no se cargó:', 'OK' if 'no se cargó' in t1 and 'no se cargó' in t2 else 'FALLA', '|', t1, '|', t2)
    ir(pg,'ajustes'); pg.wait_for_timeout(1200)
    nota=pg.text_content('#aj-prio-nota')
    print('ajustes, opciones apagadas:', 'OK' if all(pg.is_disabled(i) for i in IDS) and all(pg.is_disabled(x) for x in ['#aj-modo input[value="rapida"]','#aj-modo input[value="separar"]']) else 'FALLA')
    print('ajustes, Dos redes y Prioridad se pueden apagar:', 'OK' if not pg.is_disabled('#aj-dos') and not pg.is_disabled('#aj-prio') and 'se pueden apagar' in nota else 'FALLA')
    print('ajustes, aviso:', 'OK' if 'no se cargó' in nota and pg.get_attribute('#aj-prio-nota','class')=='mal-t' and 'Velocidad máxima vista' in nota else 'FALLA', '|', nota)
    print('ajustes, muestra lo guardado:', 'OK' if pg.get_attribute('#aj-prio','aria-checked')=='true' and pg.input_value('#aj-prio-d')=='3' else 'FALLA')
    POST.clear()
    for i in ('#aj-prio-ahorro','#aj-prio-guardar'): pg.click(i, force=True)
    pg.click('#aj-modo input[value="separar"]', force=True); pg.wait_for_timeout(800)
    print('sin módulo, los clics en lo apagado no mandan nada:', 'OK' if not POST else 'FALLA', POST)
    pg.click('#aj-dos'); pg.wait_for_timeout(1000)
    print('sin módulo, apagar Dos redes se guarda:', 'OK' if POST==[{'dosRedes':False}] else 'FALLA', POST)
    POST.clear()
    print('las demás opciones siguen activas:', 'OK' if not pg.is_disabled('#aj-quic') and not pg.is_disabled('#aj-torrent') else 'FALLA')
    estado['prioridad']={'disponible':True,'encendida':True,'activa':False,'error':'','serie':[],'top':[]}
    estado['dosRedes']={'encendida':True,'disponible':False}
    pg.wait_for_timeout(4500)
    nota2=pg.text_content('#aj-prio-nota')
    print('con el módulo, opciones activas y sin aviso:', 'OK' if not any(pg.is_disabled(i) for i in IDS) and 'no se cargó' not in nota2 and pg.get_attribute('#aj-prio-nota','class')=='tenue' else 'FALLA', '|', nota2)
    pg.click('#aj-prio'); pg.wait_for_timeout(1300)
    print('con el módulo se guarda:', 'OK' if any(x.get('prioridad') is False for x in POST) else 'FALLA', POST)
    ir(pg,'juegos'); pg.wait_for_timeout(1500)
    t1, t2 = txt(pg,'#j-prio'), txt(pg,'#j-redes')
    print('con el módulo, juegos normal:', 'OK' if 'no se cargó' not in t1+t2 and 'esperando un juego' in t1 else 'FALLA', '|', t1, '|', t2)
    print('errores:', err)
    b.close()
