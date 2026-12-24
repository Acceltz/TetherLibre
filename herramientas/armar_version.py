# Arma TetherLibre-<versión>.zip para publicarlo en GitHub (lo que baja el módulo version). Uso:
#   python3 herramientas/armar_version.py <carpeta armada con su manifiesto.json> <carpeta de salida>
# La carpeta armada lleva TetherLibre.exe, LEEME.txt, scripts/, ui/ y el manifiesto.json de armar_manifiesto.py.
import hashlib, json, os, re, sys, zipfile

raiz, salida = sys.argv[1:3]
archivos = json.load(open(os.path.join(raiz, 'manifiesto.json'), encoding='utf-8-sig'))['archivos']
rev = re.search(r"\$RevServidor = '([^']+)'", open(os.path.join(raiz, 'scripts', 'servidor.ps1'), encoding='utf-8-sig').read()).group(1)
destino = os.path.join(salida, f'TetherLibre-{rev}.zip')
with zipfile.ZipFile(destino, 'w', zipfile.ZIP_DEFLATED) as z:
    for clave, md5 in list(archivos.items()) + [('manifiesto.json', None)]:
        datos = open(os.path.join(raiz, *clave.split('\\')), 'rb').read()
        if md5 and hashlib.md5(datos).hexdigest() != md5:
            sys.exit(f'{clave} cambió después de armar el manifiesto: ármalo de nuevo.')
        z.writestr(clave.replace('\\', '/'), datos)
print(destino, hashlib.sha256(open(destino, 'rb').read()).hexdigest())
print(f'Para publicarla: gh release create {rev} "{destino}" --title "TetherLibre {rev}" --notes "..."')
