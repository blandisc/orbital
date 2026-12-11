#!/bin/zsh
# medir-ab.sh — compara dos compilaciones de Mac con -DMAC_DRIVE, alternando rondas (A, B, A, B…) para que la carga de la Mac
# pese igual en las dos (11 dic 2026). Uso: ios/scripts/medir-ab.sh <A.app> <B.app> [rondas, 3 por omisión]
# Escribe la mediana por tramo: trabas (suma de ms parados > 100 ms) y tirones (suma de ms atrasados por segundo al deslizar).
set -euo pipefail
A=${1:?A}; B=${2:?B}; N=${3:-3}; here=${0:A:h}; out=$(mktemp -d)
for i in $(seq 1 $N); do
  for v in A B; do
    app=${(P)v}
    while [ $(sysctl -n vm.loadavg | awk '{print int($2)}') -gt 12 ]; do sleep 20; done
    "$here/medir-pulido.sh" "$app" > "$out/$v-$i.txt" 2>&1 || true
  done
done
python3 - "$out" "$N" <<'PY'
import sys,re,statistics,glob,os
out,N=sys.argv[1],int(sys.argv[2])
def parse(f):
    d={}; cur=[]
    for l in open(f):
        m=re.search(r'tirones (\d+)',l)
        if m: cur.append(int(m.group(1))); continue
        m=re.search(r'resumen (\S+) trabas \d+ suma (\d+) peor (\d+)',l)
        if m:
            d[m.group(1)]=(int(m.group(2)),sum(cur),int(m.group(3))); cur=[]
    return d
res={v:[parse(f) for f in sorted(glob.glob(f'{out}/{v}-*.txt'))] for v in 'AB'}
tramos=[k for k in res['A'][0]] if res['A'] and res['A'][0] else []
tot={'A':[],'B':[]}
print(f"{'tramo':16} {'A trabas':>9} {'B trabas':>9} {'A tirones':>10} {'B tirones':>10}")
for t in tramos:
    row=[]
    for v in 'AB':
        tr=[r.get(t,(0,0,0))[0] for r in res[v]]; ti=[r.get(t,(0,0,0))[1] for r in res[v]]
        row.append((statistics.median(tr),statistics.median(ti)))
    print(f"{t:16} {row[0][0]:9.0f} {row[1][0]:9.0f} {row[0][1]:10.0f} {row[1][1]:10.0f}")
for v in 'AB':
    tot[v]=[sum(x[0]+x[1] for x in r.values()) for r in res[v]]
a,b=statistics.median(tot['A']),statistics.median(tot['B'])
print(f"TOTAL (trabas+tirones) A {a:.0f}  B {b:.0f}  mejora {100*(a-b)/a if a else 0:.0f} %   rondas A {tot['A']} B {tot['B']}")
PY
rm -rf "$out"
