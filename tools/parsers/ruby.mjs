import {loadPrism} from '@ruby/prism';
const parse=await loadPrism();

export function ranges(source) {
  const bytes=Buffer.from(source);
  const result=parse(bytes);
  if (result.errors.length) return null;
  // Prism reports bytes. Convert only code point boundaries to DOM offsets.
  const offsets=new Uint32Array(bytes.length+1);
  let byte=0, index=0;
  for (const ch of source) {
    byte+=Buffer.byteLength(ch);
    offsets[byte]=index+=ch.length;
  }
  const nodes=[];
  function visit(node) {
    const kind=node.constructor.name;
    if (/^(Call|Def|If|Unless|Case|While|Until|Array|Hash|Block|Lambda|Return|Yield|String|InterpolatedString|.*VariableWrite|ConstantWrite)Node$/.test(kind)) {
      const {startOffset,length}=node.location;
      nodes.push({kind,start:offsets[startOffset],end:offsets[startOffset+length]});
    }
    for (const child of node.childNodes()) if (child) visit(child);
  }
  visit(result.value);
  return nodes;
}
