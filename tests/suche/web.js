// Suche im Web prüfen (dieselben Fälle wie auf iPhone und Android): node tests/suche/web.js <Ordner der Web-App>/js/finder.js
const path = require('path'), Finder = require(path.resolve(process.argv[2])), c = require('./faelle.json'); let bad = 0;
for (const x of c.faelle) { const got = Finder.find(x.suche, c.liste).map(i => c.liste[i][0]); if (JSON.stringify(got) !== JSON.stringify(x.treffer)) { bad++; console.log(`FALSCH „${x.suche}“:`, got, 'erwartet', x.treffer); } }
console.log(bad ? `${bad} Fälle falsch` : `Alle ${c.faelle.length} Fälle der Suche stimmen`); process.exit(bad ? 1 : 0);
