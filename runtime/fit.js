(() => {
  const originals = new WeakMap();
  const pages = new Map();
  for (const frame of document.querySelectorAll('#stage > article')) {
    const id = frame.dataset.route.split('/')[0];
    if (!pages.has(id)) pages.set(id,[]);
    pages.get(id).push(frame);
  }

  function density(frames) {
    let peak = 0;
    for (const frame of frames) {
      const blocks = [...frame.querySelectorAll('.block')];
      const count = blocks.reduce((sum,b)=>sum+Math.max(1,b.querySelectorAll('li,tr').length,
        b.textContent.trim().split('\n').length,Math.ceil(b.textContent.length/32)),0);
      peak = Math.max(peak,count);
    }
    if (peak >= 12) return 'high';
    if (peak <= 3 && frames.every(f=>f.dataset.layout==='body')) return 'low';
    return 'normal';
  }

  // Measure siblings without activating their components or changing the current route.
  function fit(frames) {
    const mode = density(frames);
    const layouts = [], targets = [], rows = new Map();
    for (const frame of frames) {
      if (frame.hidden) frame.setAttribute('data-measuring','');
      frame.dataset.density = mode;
      delete frame.dataset.overflow;
      const layout = frame.firstElementChild;
      layouts.push(layout);
      for (const block of layout.querySelectorAll('.block')) {
        if (frame.dataset.group && frames.length > 1) {
          block.style.removeProperty('--reserved-height');
          const key = frame.dataset.group + '/' + block.dataset.key;
          if (!rows.has(key)) rows.set(key,[]);
          rows.get(key).push(block);
        }
        const el = block.firstElementChild;
        if (!el || block.classList.contains('component')) continue;
        if (!originals.has(el)) originals.set(el,el.style.fontSize);
        else el.style.fontSize = originals.get(el);
        if (el.dataset.fit !== 'false') targets.push(el);
      }
    }
    const sizes = targets.map(el=>{
      const css = getComputedStyle(el);
      return [parseFloat(css.fontSize),parseFloat(el.dataset.minSize || css.getPropertyValue('--min-size')) || 28];
    });
    const shared = [...rows.values()].filter(row=>row.length>1);
    function measure(ratio) {
      for (const row of shared) for (const b of row) b.style.removeProperty('--reserved-height');
      targets.forEach((el,i)=>{
        const [size,min] = sizes[i];
        el.style.fontSize = Math.min(size,Math.max(min,size*ratio))+'px';
      });
      const heights = shared.map(row=>Math.max(...row.map(b=>parseFloat(getComputedStyle(b).height) || b.offsetHeight)));
      shared.forEach((row,i)=>{
        for (const b of row) b.style.setProperty('--reserved-height',Math.ceil(heights[i])+'px');
      });
      const failures = new Set();
      for (const layout of layouts) {
        const css = getComputedStyle(layout);
        const offset = css.position==='static' ? layout.offsetTop : 0;
        const top = offset + parseFloat(css.paddingTop);
        const bottom = offset + layout.clientHeight - parseFloat(css.paddingBottom);
        if ([...layout.children].some(el=>getComputedStyle(el).position!=='absolute' &&
          (el.offsetTop<top-1 || el.offsetTop+el.offsetHeight>bottom+1)))
          failures.add(layout.parentElement);
      }
      for (const el of targets) {
        if (el.scrollWidth>el.clientWidth+1 || el.offsetWidth>el.parentElement.clientWidth+1)
          failures.add(el.closest('article[data-route]'));
      }
      return failures;
    }
    try {
      if (!measure(1).size) return;
      const failures = measure(0);
      if (failures.size) {
        for (const f of failures) f.dataset.overflow='true';
        return;
      }
      let low=0, high=1;
      for (let i=0;i<10;i++) {
        const mid=(low+high)/2;
        if (measure(mid).size) high=mid;
        else low=mid;
      }
      measure(low);
    } finally {
      for (const frame of frames) frame.removeAttribute('data-measuring');
    }
  }
  window.fitFrame = frame => {
    const frames = pages.get(frame.dataset.route.split('/')[0]);
    fit(frames);
    const images = frames.flatMap(f=>[...f.querySelectorAll('img')]).map(img=>img.decode().catch(()=>{}));
    window.fitReady = Promise.all([document.fonts.ready,...images]).then(()=>{
      if (frame.hidden) return;
      fit(frames);
      if (frame.dataset.overflow) console.warn(frame.dataset.route+' は文字サイズの下限でも収まりません');
    });
  };
  document.querySelector('#theme').addEventListener('load',()=>{
    const frame=document.querySelector('article:not([hidden])');
    if (frame) window.fitFrame(frame);
  });
})();
