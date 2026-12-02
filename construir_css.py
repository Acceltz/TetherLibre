import base64, glob, sys
F='/home/claude/fuentes'
fuentes=[('IBM Plex Sans','ibm-plex-sans',[400,500,600]),('JetBrains Mono','jetbrains-mono',[400,500]),('Bai Jamjuree','bai-jamjuree',[600,700])]
out=['/* Fuentes incrustadas (licencia SIL OFL 1.1): IBM Plex Sans, JetBrains Mono, Bai Jamjuree */']
for fam,slug,pesos in fuentes:
    for p in pesos:
        f=glob.glob(f'{F}/fontsource-{slug}-*/package/files/{slug}-latin-{p}-normal.woff2')[0]
        b=base64.b64encode(open(f,'rb').read()).decode()
        out.append(f"@font-face{{font-family:'{fam}';font-style:normal;font-weight:{p};font-display:swap;src:url(data:font/woff2;base64,{b}) format('woff2')}}")
out.append(open('/home/claude/kit/fuente-ui/estilo.css',encoding='utf-8').read())
open('/home/claude/kit/TetherLibre/ui/app.css','w',encoding='utf-8').write('\n'.join(out))
print('app.css', sum(len(x) for x in out)//1024, 'KB')
