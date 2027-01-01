// Run against the packaged WebAssembly, even on CI hosts without Chrome.
import assert from 'node:assert/strict';
import {existsSync, readFileSync, readdirSync} from 'node:fs';
import {join} from 'node:path';
import {gunzipSync} from 'node:zlib';
import {spinel} from '../site/editor/spinel.mjs';
import {matchCode} from '../tools/diff-core.mjs';
import {ranges} from '../tools/parsers/javascript.mjs';

const root = process.argv[2] || 'dist/site';
const unpack = name => gunzipSync(readFileSync(join(root, 'editor', name + '.gz')));
const compile = await spinel(new Response(unpack('compiler')));
const resources = JSON.parse(unpack('resources'));
let count = 0;
for (const deck of readdirSync(join(root, 'decks'))) {
  const dir = join(root, 'decks', deck);
  if (!existsSync(join(dir, 'deck.md'))) continue;
  const assets = readdirSync(dir, {recursive:true}).filter(name=>name.startsWith('assets/'));
  const request = {deck, assets, markdown:readFileSync(join(dir,'deck.md'),'utf8'), comments:false};
  let result = await compile(JSON.stringify([request, resources]));
  if (result.pairs) {
    const plans = result.pairs.map(pair=>pair[2]==='javascript'
      ? matchCode(pair, ranges(pair[0]), ranges(pair[1])) : matchCode(pair));
    result = await compile(JSON.stringify([request, resources, plans]));
  }
  assert.ok(result.html, deck + ' ' + JSON.stringify(result.error || result.compatibility));
  assert.deepEqual(result.manifest, JSON.parse(readFileSync(join(dir,'manifest.json'))), deck);
  count++;
}
assert.ok(count >= 40);
console.log('PASS Spinel preview and CLI manifests for '+count+' embedded decks');
