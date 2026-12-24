# Busca datos personales o claves en todo lo que se va a publicar: archivos del repositorio y, con --historial, cada versión de
# cada archivo y los mensajes de los commits. Termina con error si encuentra algo. Uso: python3 herramientas/revisar_privacidad.py
import re, subprocess, sys

git = lambda *a: subprocess.run(['git', *a], capture_output=True, check=True).stdout
REGLAS = {
    'clave': r'-----BEGIN [A-Z ]*PRIVATE|\bgh[pousr]_[A-Za-z0-9]{20}|github_pat_|\bsk-[A-Za-z0-9-]{20}|\bAKIA[0-9A-Z]{16}|\bAIza[0-9A-Za-z_-]{30}|\bxox[bp]-',
    'correo': r'[A-Za-z0-9._%+-]+@(?!users\.noreply\.github\.com|anthropic\.com)[A-Za-z0-9-]+\.[A-Za-z]{2,}',
    'usuario de Windows': r'(?i)[a-z]:(?:\\|/)+users(?:\\|/)+(?!usuario\b|x\b|<|\*|\$|public\b)[^\\/\s\'"]+',
    'unidad propia': r'(?<![A-Za-z])[E-Ze-z]:\\{1,2}[A-Za-z0-9]+[\\ ]',
    'carpeta subida': r'/mnt/user-data',
    'MAC': r'\b(?!02:00:00|00:00:00)(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}\b',
    'MAC dentro de una IPv6': r'(?i)\b[0-9a-f]{1,4}:[0-9a-f]{0,2}ff:fe[0-9a-f]{2}:[0-9a-f]{1,4}\b',
    'IPv6 de un proveedor': r'(?i)\b28[0-9a-f]{2}:(?!ffff)[0-9a-f]{1,4}:[0-9a-f:]+',
    'sesión': r'claude\.ai/code/session_',
}
REGLAS = {k: re.compile(v) for k, v in REGLAS.items()}
textos = []
if '--historial' in sys.argv:
    for l in git('rev-list', '--objects', '--all').decode().splitlines():
        h, _, ruta = l.partition(' ')
        if ruta and git('cat-file', '-t', h).strip() == b'blob': textos.append((ruta, git('cat-file', 'blob', h)))
    textos.append(('(mensajes de los commits)', git('log', '--all', '--format=%an %ae %cn %ce%n%B')))
else:
    for ruta in git('ls-files', '-z').decode().split('\0'):
        if ruta: textos.append((ruta, open(ruta, 'rb').read()))
vistos = set()
for ruta, b in textos:
    if ruta.endswith('revisar_privacidad.py'): continue
    if b'\0' in b[:8000]:
        if not ruta.endswith('.ico'): vistos.add(('archivo binario', ruta, ''))
        continue
    t = re.sub(r'base64,[A-Za-z0-9+/=]{500,}', '', b.decode('utf-8', 'replace'))
    for n, r in REGLAS.items():
        for m in r.finditer(t): vistos.add((n, ruta, m.group(0)[:80]))
for v in sorted(vistos): print(' | '.join(v))
print(f'{len(textos)} textos revisados, {len(vistos)} hallazgos')
sys.exit(1 if vistos else 0)
