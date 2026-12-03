# Panel sin el módulo celular: el estado no trae «celApps». Con el celular conectado, el cuadro del consumo por aplicación
# dice que no se cargó (sin culpar a otra cosa); desconectado no se muestra. Con el módulo, como antes.
import json
from playwright.sync_api import sync_playwright
fuente=open('prueba_celapps.py',encoding='utf-8').read()
exec(fuente[:fuente.index('\nerr=[]\n')])
CA=estado.pop('celApps')
err=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox'])
    pg=b.new_page(viewport={'width':1320,'height':860})
    pg.on('pageerror', lambda e: err.append(str(e))); pg.on('console', lambda m: err.append(m.text) if m.type=='error' else None)
    pg.route('http://127.0.0.1:47800/**', manejar)
    pg.goto('http://127.0.0.1:47800/#t='+'A'*43); pg.wait_for_timeout(1500)
    t=pg.text_content('#p-celapps-lista')
    print('conectado sin módulo, avisa:', 'OK' if pg.is_visible('#p-celapps') and 'no se cargó' in t and pg.locator('#p-celapps-lista .mal-t').count()==1 else 'FALLA', '|', t)
    print('el resto del panel sigue:', 'OK' if pg.locator('#p-celular .dato').count()>3 else 'FALLA')
    estado['fase']='reconectando'; pg.wait_for_timeout(4500)
    print('reconectando sin módulo, sigue el aviso:', 'OK' if pg.is_visible('#p-celapps') and 'no se cargó' in pg.text_content('#p-celapps-lista') else 'FALLA')
    estado['fase']='detenido'; estado['quiere']=False; pg.wait_for_timeout(4500)
    print('desconectado sin módulo, no se muestra:', 'OK' if pg.is_hidden('#p-celapps') else 'FALLA')
    estado['fase']='conectado'; estado['quiere']=True; estado['celApps']=CA; pg.wait_for_timeout(4500)
    l=pg.eval_on_selector_all('#p-celapps-lista .dato', "ds=>ds.map(d=>d.textContent)")
    print('con el módulo, como antes:', 'OK' if pg.is_visible('#p-celapps') and any('TetherLibre' in x for x in l) and 'no se cargó' not in ''.join(l) and pg.text_content('#p-celapps-t')=='actualizado 01:40' else 'FALLA', '|', l)
    estado['celApps']={'activo':False,'t':'','error':'','lista':[]}; pg.wait_for_timeout(4500)
    print('con el módulo y sin consumo aún, oculto:', 'OK' if pg.is_hidden('#p-celapps') else 'FALLA')
    estado['celApps']=None; pg.wait_for_timeout(4500)
    print('con el módulo y «celApps» vacío, oculto y sin aviso:', 'OK' if pg.is_hidden('#p-celapps') and 'no se cargó' not in pg.text_content('#p-celapps-lista') else 'FALLA')
    estado['celApps']=CA; pg.wait_for_timeout(4500); estado.pop('celApps'); pg.wait_for_timeout(4500)
    print('de con módulo a sin módulo, sin la hora vieja:', 'OK' if pg.text_content('#p-celapps-t')=='' and 'no se cargó' in pg.text_content('#p-celapps-lista') else 'FALLA')
    print('errores:', err)
    b.close()
