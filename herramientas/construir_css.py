# Arma ui/app.css: las fuentes incrustadas (SIL OFL 1.1) que ya trae el app.css actual + fuente-ui/estilo.css.
# Uso: python3 herramientas/construir_css.py
import os
aqui = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # la raíz del repositorio
css = os.path.join(aqui, 'ui', 'app.css')
fuentes = [l for l in open(css, encoding='utf-8').read().split('\n') if l.startswith('/* Fuentes incrustadas') or l.startswith('@font-face')]
if not fuentes: raise SystemExit('ui/app.css no trae las fuentes incrustadas')
open(css, 'w', encoding='utf-8', newline='\n').write('\n'.join(fuentes + [open(os.path.join(aqui, 'fuente-ui', 'estilo.css'), encoding='utf-8').read()]))
print('app.css', os.path.getsize(css) // 1024, 'KB')
