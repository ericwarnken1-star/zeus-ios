// „Meine Bereiche“ im Web prüfen (dieselben Fälle wie auf iPhone und Android): node tests/bereiche/web.js <Ordner der Web-App>/js/bereiche.js
// Mit „neu“ dahinter schreibt es testfaelle.json aus der Vorlage neu.
const fs = require('fs'), path = require('path'), file = path.join(__dirname, 'testfaelle.json'), R = new Function(fs.readFileSync(process.argv[2], 'utf8') + '; return AreaRules;')();
const F = (...apps) => ({ kind: 'folder', apps }), A = dest => ({ kind: 'app', dest }), W = dest => ({ kind: 'widget', dest }), C = { kind: 'coach' }, H = { kind: 'heart' };
const DAY = F('TAGESFORM', 'LIVE', 'LEVEL'), FIT = F('GPS', 'NACHTRAGEN', 'KIPLAN', 'KRAFT', 'REKORDE', 'GERAETE', 'ROUTEN', 'ENTDECKEN', 'ATMEN'), WOHL = F('BUDDY', 'WERTE', 'BLUTDRUCK', 'STIMMUNG', 'ZYKLUS', 'MEDIS', 'ENTDECKEN', 'ATMEN'), FRIENDS = F('FREUNDE', 'REKORDE', 'ROUTEN', 'KONTO');
const start = [[C, H, A('TAGESFORM'), A('GPS'), A('WASSER'), A('UHR'), DAY, FIT, WOHL, FRIENDS], [W('TAGESFORM'), W('STATISTIK'), W('ERNAEHRUNG'), W('LEVEL'), W('PLAN')]], old = [[A('STATISTIK'), F('TAGESFORM', 'WOCHE', 'STATISTIK', 'BERICHT', 'LIVE', 'LEVEL'), F('ANGEBOTE', 'VORRAT'), F('KONTO', 'WUSEL', 'PLAN', 'FOTO_ESSEN')], []];
const all = [...new Set([...R.LIST.flatMap(a => a[4]), ...R.TABS.flat().map(t => t[0]), ...Object.keys(R.INSIDE), 'UHR', 'LEVEL', 'KONTO', 'ENTDECKEN'])], keys = R.LIST.map(a => a[0]);
const offs = [[], ['training'], ['food'], ['cycle'], ['friends'], ['training', 'friends'], ['training', 'cycle'], ['mood', 'meds', 'values', 'cycle'], ['mood', 'meds', 'values', 'cycle', 'buddy'], ['coach', 'food'], keys];
const cases = { bereiche: R.LIST.map(([k, name, was, , seiten]) => ({ k, name, was, seiten })), reiter: R.TABS.map(t => t.map(([d, name]) => ({ d, name }))), haupt: Object.fromEntries(all.map(d => [d, R.main(d)])),
  menue: offs.map(aus => ({ aus, zeigt: R.menu(all, aus) })), alle: all, start, seiten: offs.map(aus => ({ aus, zeigt: R.home(start, aus, i => i.dest) })), alt: old, neu: R.tidy(old) };
if (process.argv[3] === 'neu') fs.writeFileSync(file, JSON.stringify(cases, null, 1) + '\n');
const same = JSON.stringify(cases) === JSON.stringify(JSON.parse(fs.readFileSync(file, 'utf8'))); console.log(same ? 'Alle Fälle für „Meine Bereiche“ stimmen' : 'FALSCH: Das Web rechnet anders als testfaelle.json'); process.exit(same ? 0 : 1);
