const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');

const project = path.resolve(__dirname, '..');
const config = require('../firebase.json');
assert.equal(config.hosting.public, 'build/release-web');
const root = path.join(project, config.hosting.public);
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const manifest = JSON.parse(read('manifest.json'));

assert.equal(manifest.short_name, 'DGRL');
assert.ok(read('index.html').includes('<title>DGRL'));
for (const file of ['flutter_bootstrap.js','main.dart.js','report.js',...manifest.icons.map(i=>i.src)]) {
  assert.ok(fs.statSync(path.join(root,file)).size > 0, file);
}
const app = read('main.dart.js');
for (const local of ['127.0.0.1:9099','127.0.0.1:5001','localhost:5001','10.0.2.2:5001']) {
  assert.ok(!app.includes(local), 'Unexpected local endpoint in release: ' + local);
}
assert.ok(app.includes('httpsCallable') || app.includes('cloudfunctions.net'), 'Expected hosted functions callable');
assert.ok(!app.includes('prepareLocalAuth('), 'Local Auth bootstrap in compiled app');
assert.ok(!fs.existsSync(path.join(root,'main.dart.js.map')), 'Review source maps before publishing');
console.log('Release assets, manifest and endpoint checks passed.');
