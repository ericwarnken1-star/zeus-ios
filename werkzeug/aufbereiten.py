"""Macht aus OpenStreetMap-Routen-Relationen den DigiFit-Katalog.
Aufruf: python3 -I aufbereiten.py <relationen.jsonl> <orte.jsonl> <ziel.jsonl>
relationen: je Zeile {"id", "tags": {}, "ways": [[rolle, [[lat, lon], ...]], ...]} in der Reihenfolge der Relation
orte: je Zeile [name, art, lat, lon]"""
import json, math, re, sys, collections
R = 6371008.8
KIND = {'running': 'run', 'fitness_trail': 'run', 'hiking': 'hike', 'foot': 'hike', 'walking': 'hike', 'bicycle': 'cycle', 'mtb': 'cycle'}
KM = {'run': (1.5, 45), 'hike': (2, 35), 'cycle': (5, 120)}
def dist(a, b):
    r = math.pi / 180; x = math.sin((b[0]-a[0])*r/2)**2 + math.cos(a[0]*r)*math.cos(b[0]*r)*math.sin((b[1]-a[1])*r/2)**2
    return 2*R*math.asin(min(1, math.sqrt(x)))
def length(l): return sum(dist(a, b) for a, b in zip(l, l[1:]))
def off(p, a, b):
    k = math.pi/180*R; c = math.cos(math.radians(a[0])); bx = (b[1]-a[1])*k*c; by = (b[0]-a[0])*k; px = (p[1]-a[1])*k*c; py = (p[0]-a[0])*k
    q = bx*bx+by*by; t = min(1, max(0, (px*bx+py*by)/q)) if q else 0; return math.hypot(px-t*bx, py-t*by)
def thin(l, tol):
    keep = {0, len(l)-1}; todo = [(0, len(l)-1)]
    while todo:
        a, b = todo.pop(); at = -1; far = tol
        for i in range(a+1, b):
            d = off(l[i], l[a], l[b])
            if d > far: far = d; at = i
        if at > 0: keep.add(at); todo += [(a, at), (at, b)]
        # Rundwege: Start = Ziel, dann ist jeder Punkt „weit weg“ und die Teilung klappt von selbst
    return [p for i, p in enumerate(l) if i in keep]
GAP = 30
def stitch(ways):
    """Wege der Reihe nach zu einer Linie verbinden. None, wenn Lücken oder Abzweige bleiben: lieber keine Route als eine falsche."""
    w = [g for role, g in ways if len(g) > 1 and role in ('', 'main', 'forward', 'route', 'trail')]
    if not w or any(role == 'backward' for role, _ in ways): return None
    if len(w) == 1: return w[0]
    best = None
    for first in (w[0], w[0][::-1]):
        line = list(first); ok = True
        for g in w[1:]:
            a, b = dist(line[-1], g[0]), dist(line[-1], g[-1])
            if min(a, b) > GAP:
                # Kreisel oder Rundstück: Einstieg mitten im Weg, der geschlossen ist
                if dist(g[0], g[-1]) < 1:
                    i = min(range(len(g)), key=lambda i: dist(line[-1], g[i]))
                    if dist(line[-1], g[i]) <= GAP: line += g[i:] + g[1:i+1]; continue
                ok = False; break
            line += (g if a <= b else g[::-1])[1 if min(a, b) < 1 else 0:]
        if ok: best = line; break
    return best
STATE = re.compile(r'gesperrt|ehemalig|geplant|stillgelegt|entfällt|aufgelassen|alternativ|umleitung|zuweg|zubringer', re.I)
PLAIN = re.compile(r'^(rundweg|rundwanderweg|wanderweg|weg|route|tour|nr\.?|rund|laufstrecke|strecke)?[\s\-]*[a-zäöü]{0,2}[\s\-]?\d{0,3}\s?[a-z]?$', re.I)
COLOR = {'red': 'rot', 'blue': 'blau', 'green': 'grün', 'yellow': 'gelb', 'black': 'schwarz', 'white': 'weiß', 'orange': 'orange', 'brown': 'braun', 'purple': 'lila'}
def cut(s, n): return s if len(s) <= n else s[:n-1].rstrip(' ,-–') + '…'
def main(rel, orte, ziel):
    places = [json.loads(l) for l in open(orte)]; grid = collections.defaultdict(list); big = [p for p in places if p[1] in ('city', 'town')]
    for p in places: grid[int(p[2]*10), int(p[3]*7)].append(p)
    def place(la, lo):
        c = [p for i in (-1, 0, 1) for j in (-1, 0, 1) for p in grid[int(la*10)+i, int(lo*7)+j]]
        if not c: return None
        p = min(c, key=lambda p: dist((la, lo), p[2:4])); name = p[0]
        if p[1] == 'suburb':
            t = min(big, key=lambda t: dist((la, lo), t[2:4]) / (3 if t[1] == 'city' else 1)); name = t[0] if t[0] in p[0] else f'{t[0]}-{p[0]}'
        return cut(name, 80)
    why = collections.Counter(); out = []
    for line in open(rel):
        r = json.loads(line); t = r['tags']; kind = KIND.get(t.get('route'))
        name = re.sub(r'\s+', ' ', t.get('name', '')).strip()
        if not kind: why['Art'] += 1; continue
        if t.get('state') in ('proposed', 'alternate', 'temporary', 'connection') or t.get('access') in ('no', 'private') or STATE.search(name) or 'disused:route' in t: why['gesperrt oder nur geplant'] += 1; continue
        l = stitch(r['ways'])
        if not l: why['Lücken oder Abzweige'] += 1; continue
        m = length(l); lo, hi = KM[kind]
        if not lo*1000 <= m <= hi*1000: why['zu kurz oder zu lang'] += 1; continue
        said = re.match(r'^\s*(\d+(?:[.,]\d+)?)\s*(km)?\s*$', t.get('distance', ''))
        if said and not .75 < m/1000/max(.1, float(said[1].replace(',', '.'))) < 1.33: why['Länge passt nicht zur Angabe'] += 1; continue
        loop = dist(l[0], l[-1]) < 60
        if loop: l = l + [l[0]] if l[0] != l[-1] else l
        else:
            # hin und zurück auf fast demselben Punkt gibt es nicht als Rundweg; Strecken bleiben Strecken
            pass
        o = place(*l[0])
        if not o: why['kein Ort in der Nähe'] += 1; continue
        if len(name) < 4 or PLAIN.match(name):
            word = {'run': 'Laufstrecke', 'hike': 'Rundweg' if loop else 'Wanderweg', 'cycle': 'Radrunde' if loop else 'Radroute'}[kind]
            name = f'{name} {o}' if len(name) > 5 else f'{word} {name} {o}'.replace('  ', ' ')
        p = [[round(a, 5), round(b, 5)] for a, b in thin(l, 8 if kind != 'cycle' else 12)]
        if len(p) > 1000: why['zu viele Punkte'] += 1; continue
        art = {'run': 'Trimm-Dich-Pfad' if t['route'] == 'fitness_trail' else 'Laufstrecke', 'hike': 'Wanderweg', 'cycle': 'Mountainbike-Strecke' if t['route'] == 'mtb' else 'Radroute'}[kind]
        d = [f'{art}, {"Rundweg" if loop and kind != "cycle" else "Runde" if loop else "Start und Ziel an verschiedenen Orten"}.']
        ends = [t.get('from', '').strip(), t.get('to', '').strip()]
        if not loop and all(ends) and ends[0].lower() != ends[1].lower() and len(''.join(ends)) < 90: d.append(f'Von {ends[0]} nach {ends[1]}.')
        for k in ('symbol', 'operator', 'ref'): t[k] = '' if re.search(r'https?:|www\.', t.get(k, ''), re.I) else t.get(k, '')
        if t.get('symbol') and len(t['symbol']) < 90: d.append(f'Markierung: {t["symbol"].strip().rstrip(".")}.')
        elif t.get('ref') and len(t['ref']) < 20: d.append(f'Wegzeichen: {t["ref"]}.')
        if t.get('operator') and len(t['operator']) < 70: d.append(f'Betreut von: {t["operator"].strip().rstrip(".")}.')
        out.append(dict(ref=str(r['id']), title=cut(name, 60), description=cut(' '.join(d), 300), kind=kind, loop=loop, place=o, distance_m=round(m), points=p))
    # Doppelte: gleicher Name, fast gleicher Start, fast gleiche Länge
    seen = collections.defaultdict(list); final = []
    for r in sorted(out, key=lambda r: int(r['ref'])):
        k = (r['title'].lower(), r['kind'])
        if any(dist(r['points'][0], x['points'][0]) < 400 and abs(r['distance_m']-x['distance_m']) < 300 for x in seen[k]): why['doppelt'] += 1; continue
        seen[k].append(r); final.append(r)
    with open(ziel, 'w') as f:
        for r in final: f.write(json.dumps(r, ensure_ascii=False, separators=(',', ':')) + '\n')
    print('Routen:', len(final), dict(collections.Counter(r['kind'] for r in final)), 'Rundwege:', sum(r['loop'] for r in final)); print('Weggelassen:', dict(why))
    print('Punkte im Schnitt:', sum(len(r['points']) for r in final)//max(1, len(final)))
if __name__ == '__main__': main(*sys.argv[1:])
