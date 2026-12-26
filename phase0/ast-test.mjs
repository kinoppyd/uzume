import assert from 'node:assert/strict';
import {diff} from './ast.mjs';
const before = '# 倍にする\nnumbers.map do |n|\n  n * 2\nend';
const after = 'numbers.map { |n| n * 2 }';
const plan = diff(before,after);
assert.equal(plan.mode,'ast');
const expr = plan.moves.find(m=>m.text==='n * 2');
assert.ok(expr);
assert.notEqual(expr.from,expr.to);
for(const [text,start] of [[before,expr.from],[after,expr.to]]) {
  assert.equal(Buffer.from(text).subarray(start,start+expr.length).toString(),'n * 2');
}
console.log('matched',expr);
assert(!diff(before,after.replace('2','3')).moves.some(m=>m.text==='n * 2'));
assert(!diff(before,'# n * 2').moves.length);
assert(!diff('x * 2\nx * 2','x * 2').moves.length);
assert.equal(diff('a.b.c','a.b.c').moves.length,1);
for (const [source,lang] of [['numbers.map { |n|\n','ruby'],['未知の言語\n','other']]) {
  const result = diff(before,source,lang);
  assert.equal(result.mode,'lines');
  assert.equal(result.after,source);
  assert.equal(result.before,before);
  assert.equal(result.changed.newEnd,2);
}
console.log('PASS byte ranges, changed literal, comments, repeated/nested calls and fallback');
