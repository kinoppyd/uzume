import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';

const pairs=[
  ['# 🍣\nputs name.strip','# 🍣\nfoo(name.strip)','ruby'],
  ['// 🍣\nshow(name.trim())','// 🍣\nprint(name.trim())','javascript'],
  ['list = [\n  foo(),\n  bar()\n]\nputs list','puts 1\nlist = [\n  foo(),\n  bar()\n]','ruby'],
  ['puts item\nputs item','puts item','ruby'],
  ['const a = ;\nkeep();','keep();','javascript'],
  ['hello\nworld','world\nhello','unknown']
];
const plans=JSON.parse(execFileSync('node',['tools/diff.mjs'],{input:JSON.stringify(pairs)}));
for (const [i,plan] of plans.entries()) {
  const [from,to]=pairs[i];
  for(const m of plan.moves) assert.equal(from.slice(m.from,m.from+m.length),to.slice(m.to,m.to+m.length));
  for(const k of ['from','to']){
    let end=0;
    for(const m of plan.moves.toSorted((a,b)=>a[k]-b[k])){
      assert.ok(m[k]>=end);
      end=m[k]+m.length;
    }
  }
}
assert.deepEqual(plans.map(p=>p.mode),['ast','ast','ast','ast','lines','lines']);
assert.deepEqual(plans.map(p=>p.moves.length),[1,1,4,0,1,2]);
console.log('PASS UTF-16, multiline ranges, duplicate exclusion and fallback');
