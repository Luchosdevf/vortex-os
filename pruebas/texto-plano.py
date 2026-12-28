#!/usr/bin/env python3
# Todo Text y Label declara su formato: sin él, Qt decide solo y un nombre de fuera (canción, red Wi-Fi,
# aparato, archivo, título) con etiquetas se pinta como HTML y puede descargar direcciones de internet.
# Se corre desde la raíz del repositorio.
import re, sys, pathlib
def mascara(s):
    # comentarios y cadenas -> espacios, para contar llaves
    out=list(s); i=0; n=len(s); prev=''
    def tapa(a,b):
        for k in range(a,b):
            if out[k]!='\n': out[k]=' '
    while i<n:
        c=s[i]
        if s.startswith('//',i):
            j=s.find('\n',i); j=n if j<0 else j; tapa(i,j); i=j; continue
        if s.startswith('/*',i):
            j=s.find('*/',i+2); j=n if j<0 else j+2; tapa(i,j); i=j; continue
        if c in '"\'`' or (c=='/' and prev in '(,=:[!&|?{};'):
            j=i+1; clase=False
            while j<n and (s[j]!=c or clase):
                if s[j]=='\\': j+=1
                elif c=='/' and s[j]=='[': clase=True
                elif c=='/' and s[j]==']': clase=False
                elif s[j]=='\n' and c!='`': break
                j+=1
            tapa(i+1,j); i=j+1; prev='x'; continue
        if not c.isspace(): prev=c
        i+=1
    return ''.join(out)
PAT=re.compile(r'(?<![\w.])(?:[A-Z]\w*\.)?(?:Text|Label)[ \t]*\{')
def bloques(s):
    m=mascara(s)
    for h in PAT.finditer(m):
        a=h.end()-1; d=0; prop=[]
        for k in range(a,len(m)):
            if m[k]=='{': d+=1
            elif m[k]=='}':
                d-=1
                if d==0: break
            if d==1: prop.append(m[k])
        yield a,k,''.join(prop)
total = 0
for r in ('shell', 'apps', 'rust', 'config'):
    for p in pathlib.Path(r).rglob('*.qml'):
        if 'mascota' in str(p) or 'target' in p.parts:
            continue
        t = p.read_text()
        for a, _, propio in bloques(t):
            if not re.search(r'\btextFormat\s*:', propio):
                print(f"  MAL {p}:{t[:a].count(chr(10)) + 1} Text sin textFormat")
                total += 1
sys.exit(1 if total else 0)
