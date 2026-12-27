import {readFileSync} from 'node:fs';

import {matchCode} from './diff-core.mjs';

// Language adapters return half-open UTF-16 ranges or null on syntax errors.
const parsers=new Map([
  ['ruby',()=>import('./parsers/ruby.mjs')],
  ['javascript',()=>import('./parsers/javascript.mjs')]
]);
async function plan(pair) {
  const [before,after,lang]=pair;
  const adapter=await parsers.get(lang)?.();
  return matchCode(pair,adapter?.ranges(before),adapter?.ranges(after));
}
const plans=[];
for (const pair of JSON.parse(readFileSync(0,'utf8'))) plans.push(await plan(pair));
console.log(JSON.stringify(plans));
