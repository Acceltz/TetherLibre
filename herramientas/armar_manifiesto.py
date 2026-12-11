# Escribe manifiesto.json en una carpeta armada del programa: ruta (con \) y MD5 de TetherLibre.exe, LEEME.txt y todo
# scripts/ y ui/. Usa las mismas rutas permitidas que el motor (Revisar-Pendientes) y se detiene si algo no cabe en ellas.
import hashlib, json, os, re, sys

PERMITIDA = re.compile(r'^(TetherLibre\.exe|LEEME\.txt|scripts(\\[a-z0-9_-]+)?\\[a-z0-9_-]+(\.[a-z0-9_-]+)*\.ps1'
                       r'|ui(\\[a-z0-9_-]+)?\\[a-z0-9_-]+(\.[a-z0-9_-]+)*\.(html|js|css|svg|png))$')

raiz = sys.argv[1]
rutas = ['TetherLibre.exe', 'LEEME.txt']
for sub in ('scripts', 'ui'):
    for d, _, fs in os.walk(os.path.join(raiz, sub)):
        rutas += [os.path.relpath(os.path.join(d, f), raiz) for f in fs]
archivos = {}
for rel in sorted(rutas):
    clave = rel.replace('/', '\\')
    if not PERMITIDA.fullmatch(clave):
        sys.exit(f'No cabe en las rutas permitidas del motor: {clave}')
    with open(os.path.join(raiz, rel), 'rb') as f:
        archivos[clave] = hashlib.md5(f.read()).hexdigest()
with open(os.path.join(raiz, 'manifiesto.json'), 'w', encoding='utf-8', newline='\r\n') as f:
    json.dump({'archivos': archivos}, f, ensure_ascii=False, indent=1)
    f.write('\n')
print(f'manifiesto.json: {len(archivos)} archivos')
