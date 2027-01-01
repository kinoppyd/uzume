import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';

const pairs=[
  ['# 🍣\nputs name.strip','# 🍣\nfoo(name.strip)','ruby'],
  ['// 🍣\nshow(name.trim())','// 🍣\nprint(name.trim())','javascript'],
  ['list = [\n  foo(),\n  bar()\n]\nputs list','puts 1\nlist = [\n  foo(),\n  bar()\n]','ruby'],
  ['puts item\nputs item','puts item','ruby'],
  ['const a = ;\nkeep();','keep();','javascript'],
  ['hello\nworld','world\nhello','unknown'],
  ['puts "日本語🍣"\n(','puts "日本語🍣"','ruby'],
  ['puts "🍣"\n日本語.strip','foo(日本語.strip)','ruby']
];
const plans=JSON.parse(execFileSync('bundle',['exec','ruby','-r./lib/uzume','-e',
  'puts JSON.generate(Uzume::Motion.diff(JSON.parse(STDIN.read)))'],{input:JSON.stringify(pairs)}));
// A Ruby-only deck must work even if node is not on PATH.
const rubyPairs=pairs.filter(pair=>pair[2]==='ruby');
const rubyPlans=JSON.parse(execFileSync('bundle',['exec','ruby','-r./lib/uzume','-e',
  'ENV["PATH"]="/no-tools"; puts JSON.generate(Uzume::Motion.diff(JSON.parse(STDIN.read)))'],{input:JSON.stringify(rubyPairs)}));
assert.deepEqual(rubyPlans,plans.filter(plan=>plan.language==='ruby'));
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
assert.deepEqual(plans.map(p=>p.mode),['ast','ast','ast','ast','lines','lines','lines','ast']);
assert.deepEqual(plans.map(p=>p.moves.length),[1,1,4,0,1,2,1,1]);
console.log('PASS UTF-16, multiline ranges, duplicate exclusion and fallback');
