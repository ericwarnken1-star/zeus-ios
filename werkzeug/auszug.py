"""Liest die gefilterte PBF und schreibt relationen.jsonl für aufbereiten.py und orte.jsonl.
Aufruf: python3 -I auszug.py <routen.osm.pbf> <orte.osm.pbf> <zielordner>"""
import json, sys, osmium
ROUTE = {'running', 'fitness_trail', 'hiking', 'foot', 'walking', 'bicycle', 'mtb'}; FAR = {'iwn', 'nwn', 'icn', 'ncn'}
KEEP = ('route', 'name', 'ref', 'distance', 'state', 'access', 'symbol', 'operator', 'from', 'to', 'network', 'disused:route')
class Rel(osmium.SimpleHandler):
    def __init__(s): super().__init__(); s.rel = []; s.need = set(); s.why = {}
    def relation(s, r):
        t = r.tags
        if t.get('type') != 'route' or t.get('route') not in ROUTE: return
        if t.get('network') in FAR: s.why['Fernweg'] = s.why.get('Fernweg', 0) + 1; return
        m = [(m.type, m.ref, m.role) for m in r.members]
        if any(k == 'r' for k, _, _ in m): s.why['aus Teilrouten'] = s.why.get('aus Teilrouten', 0) + 1; return
        w = [(ref, role) for k, ref, role in m if k == 'w']
        if not w: return
        s.rel.append((r.id, {k: t[k] for k in KEEP if k in t}, w)); s.need.update(x[0] for x in w)
class Way(osmium.SimpleHandler):
    def __init__(s, need): super().__init__(); s.need = need; s.geo = {}
    def way(s, w):
        if w.id in s.need and all(n.location.valid() for n in w.nodes): s.geo[w.id] = [[round(n.lat, 6), round(n.lon, 6)] for n in w.nodes]
class Place(osmium.SimpleHandler):
    def __init__(s, f): super().__init__(); s.f = f; s.n = 0
    def node(s, n):
        if n.tags.get('place') in ('city', 'town', 'village', 'suburb') and 'name' in n.tags: s.f.write(json.dumps([n.tags['name'], n.tags['place'], n.location.lat, n.location.lon], ensure_ascii=False) + '\n'); s.n += 1
def main(pbf, orte, ziel):
    r = Rel(); r.apply_file(pbf); w = Way(r.need); w.apply_file(pbf, locations=True); miss = 0
    with open(ziel + '/relationen.jsonl', 'w') as f:
        for i, t, ways in r.rel:
            if any(a not in w.geo for a, _ in ways): miss += 1; continue
            f.write(json.dumps(dict(id=i, tags=t, ways=[[role, w.geo[a]] for a, role in ways]), ensure_ascii=False) + '\n')
    with open(ziel + '/orte.jsonl', 'w') as f: p = Place(f); p.apply_file(orte)
    print('Relationen', len(r.rel), 'über die Grenze', miss, r.why, 'Orte', p.n)
if __name__ == '__main__': main(*sys.argv[1:])
