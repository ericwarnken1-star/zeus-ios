// „Heute steht an“ im Web prüfen (dieselben Fälle wie auf iPhone und Android): node tests/heute/web.js <Ordner der Web-App>/js/today.js
const path = require('path'), assert = require('assert'), Today = require(path.resolve(process.argv[2])), c = require('./faelle.json'); let bad = 0;
for (const x of c.faelle) { const got = Today.items(x.ein); try { assert.deepStrictEqual(got, x.aus); } catch { bad++; console.log(`FALSCH „${x.fall}“:`, got, 'erwartet', x.aus); } }
console.log(bad ? `${bad} Fälle falsch` : `Alle ${c.faelle.length} Fälle von „Heute steht an“ stimmen`); process.exit(bad ? 1 : 0);
