# Mapa mundial para TetherLibre: Natural Earth 1:110m (dominio público), proyección equirectangular, sin la Antártida.
import json, sys
d = json.load(open(sys.argv[1], encoding='utf-8'))
W, N, S = 1000, 84.0, -58.0
H = round(W * (N - S) / 360)
def xy(lon, lat):
    return round((lon + 180) * W / 360), round((N - max(S, min(N, lat))) * W / 360)
paths = {}
for f in d['features']:
    p = f['properties']; c = p['ISO_A2'] if p['ISO_A2'] != '-99' else p['ISO_A2_EH']
    if c in ('-99', 'AQ'): continue
    g = f['geometry']; polys = g['coordinates'] if g['type'] == 'MultiPolygon' else [g['coordinates']]
    out = []
    for poly in polys:
        for ring in poly:
            pts = []
            for lon, lat in ring:
                q = xy(lon, lat)
                if not pts or q != pts[-1]: pts.append(q)
            if len(pts) < 3: continue
            fmt = lambda v: ('%g' % v)
            out.append('M' + ' '.join(fmt(x) + ' ' + fmt(y) for x, y in pts) + 'Z')
    paths[c] = paths.get(c, '') + ''.join(out)
js = 'const MAPA = ' + json.dumps({'w': W, 'h': H, 'p': paths}, separators=(',', ':'), ensure_ascii=True) + ';'
open(sys.argv[2], 'w', encoding='utf-8', newline='\n').write(js)
print(len(paths), 'países', len(js) // 1024, 'KB', 'alto', H)
