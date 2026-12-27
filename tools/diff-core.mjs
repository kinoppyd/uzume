function lines(source) {
  return Array.from(source.matchAll(/[^\n]+/g),m=>({kind:'line',start:m.index,end:m.index+m[0].length}));
}
function unique(source,nodes) {
  const result=new Map();
  for (const {kind,start,end} of nodes) {
    const text=source.slice(start,end);
    if (!text.trim()) continue;
    const key=kind+'\0'+text;
    result.set(key,result.has(key)?null:{start,text,kind});
  }
  return result;
}
export function matchCode([before,after,lang],left,right) {
  const ast=left && right;
  const source=unique(before,ast?left:lines(before));
  const target=unique(after,ast?right:lines(after));
  const candidates=[];
  for (const [key,item] of source) {
    const other=target.get(key);
    if (item && other) candidates.push({...item,to:other.start});
  }
  // Prefer the largest shared subtree, but move its lines independently
  // so an inline box never swallows line breaks in the browser.
  const moves=[];
  const usedBefore=new Uint8Array(before.length), usedAfter=new Uint8Array(after.length);
  for (const {start:from,to,text,kind} of candidates.sort((a,b)=>b.text.length-a.text.length)) {
    if (usedBefore[from] || usedAfter[to]) continue;
    usedBefore.fill(1,from,from+text.length);
    usedAfter.fill(1,to,to+text.length);
    for (const part of text.matchAll(/[^\n]+/g)) {
      if (!part[0].trim()) continue;
      moves.push({from:from+part.index,to:to+part.index,length:part[0].length,kind});
    }
  }
  return {mode:ast?'ast':'lines',language:lang,moves};
}
