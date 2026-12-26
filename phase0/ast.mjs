// Build-time experiment using the WASM parser. Offsets stay in UTF-8 bytes.
import { loadPrism } from '@ruby/prism';
const parse = await loadPrism();

function expressions(source) {
  const bytes = Buffer.from(source);
  const result = parse(bytes);
  if (result.errors.length) return null;
  const groups = new Map();
  function visit(node) {
    const kind = node.constructor.name;
    // Match whole call subtrees, not substrings inside comments or strings.
    if (kind === 'CallNode') {
      const {startOffset:start, length} = node.location;
      const text = bytes.subarray(start, start+length).toString();
      const key = JSON.stringify([kind,text]);
      if (!groups.has(key)) groups.set(key, []);
      groups.get(key).push({kind,text,start,length});
    }
    for (const child of node.childNodes()) if (child) visit(child);
  }
  visit(result.value);
  return groups;
}

export function diff(before, after, lang='ruby') {
  const left = lang === 'ruby' && expressions(before);
  const right = lang === 'ruby' && expressions(after);
  if (!left || !right) {
    // Preserve both sources including empty lines and keep the change visible.
    const a = before.split('\n'), b = after.split('\n');
    let i=0, j=0;
    while (i < Math.min(a.length,b.length) && a[i] === b[i]) i++;
    while (j < Math.min(a.length,b.length)-i && a.at(-1-j) === b.at(-1-j)) j++;
    return {mode:'lines',before,after,changed:{start:i,oldEnd:a.length-j,newEnd:b.length-j}};
  }
  const moves = [];
  for (const [key, group] of left) {
    const matches = right.get(key);
    if (group.length !== 1 || matches?.length !== 1) continue;
    const {kind,text,start:from,length} = group[0];
    const to = matches[0].start;
    // The walk is preorder. A matched parent owns its entire span.
    if (!moves.some(m=>m.from<=from && from+length<=m.from+m.length ||
                      m.to<=to && to+length<=m.to+m.length))
      moves.push({kind,text,from,to,length});
  }
  return {mode:'ast',before,after,moves};
}
