// Split only text nodes. Keep links, emphasis and event listeners on the
// original elements. Restore the exact Text objects on completion or skip.
(() => {
  function segments(text,unit) {
    if (unit==='line') return text.split(/(\n)/);
    if (Intl.Segmenter) {
      const granularity=unit==='word'?'word':'grapheme';
      return Array.from(new Intl.Segmenter('ja',{granularity}).segment(text),s=>s.segment);
    }
    return unit==='word'?text.split(/(\s+)/):Array.from(text);
  }
  window.uzumeUnits=(el,unit,cleanup)=>{
    if(unit==='item') return [...el.querySelectorAll(':scope > :is(ul,ol) > li')];
    const root=unit==='line'?el.querySelector('pre code'):el;
    if(!root || el.classList.contains('component')) return [];
    if(unit==='line' && root.querySelector('samp')){
      const lines=[...root.querySelectorAll('samp')].filter(line=>line.textContent.trim());
      for(const line of lines) line.dataset.unit='line';
      cleanup.push(()=>lines.forEach(line=>delete line.dataset.unit));
      return lines;
    }
    const walker=document.createTreeWalker(root,NodeFilter.SHOW_TEXT);
    const texts=[];
    while(walker.nextNode()) {
      const node=walker.currentNode;
      if(node.data.trim() && !node.parentElement.closest('script,style,textarea,svg')) texts.push(node);
    }
    const units=[];
    const parts=texts.map(node=>segments(node.data,unit));
    // Keep long documents operable even with accidental per-character cues.
    if(parts.reduce((n,list)=>n+list.length,0)>1000) return [];
    texts.forEach((node,index)=>{
      const nodes=parts[index].map(text=>{
        if(!text.trim()) return document.createTextNode(text);
        const span=document.createElement('span');
        span.dataset.unit=unit;
        span.textContent=text;
        units.push(span);
        return span;
      });
      node.replaceWith(...nodes);
      cleanup.push(()=>{
        nodes[0].replaceWith(node);
        for(const part of nodes.slice(1)) part.remove();
      });
    });
    return units;
  };
})();
