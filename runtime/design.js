(() => {
  const stage=document.querySelector('#stage');
  const config=JSON.parse(document.body.dataset.design);
  const system=matchMedia('(prefers-color-scheme: dark)');
  const reduced=matchMedia('(prefers-reduced-motion: reduce)');
  const frames=[...stage.querySelectorAll('article[data-route]')];
  const viewer=document.createElement('div');
  viewer.id='image-zoom';
  viewer.hidden=true;
  viewer.innerHTML='<img alt=""><button aria-label="拡大を閉じる">×</button><div></div>';
  stage.append(viewer);
  let origin,automatic=false;
  function dismiss(){
    if(viewer.hidden)return;
    viewer.hidden=true;
    viewer.firstChild.getAnimations().forEach(a=>a.cancel());
    if(!automatic && origin?.isConnected)origin.focus({preventScroll:true});
    origin=null;
    automatic=false;
  }
  function expand(image,auto){
    origin=image;
    automatic=auto;
    const copy=viewer.firstChild;
    copy.src=image.currentSrc||image.src;
    copy.alt=image.alt;
    viewer.lastChild.textContent=image.dataset.caption||'';
    viewer.hidden=false;
    viewer.setAttribute('role',auto?'group':'dialog');
    viewer.setAttribute('aria-label',image.alt||'画像の拡大');
    viewer.dataset.mode=auto?'step':'manual';
    if(!auto)viewer.querySelector('button').focus({preventScroll:true});
    if(!reduced.matches&&!window.uzumeStatic){
      const rect=image.getBoundingClientRect(), base=stage.getBoundingClientRect();
      const x=(rect.left+rect.width/2-base.left)/base.width-.5;
      const y=(rect.top+rect.height/2-base.top)/base.height-.5;
      const css=getComputedStyle(stage);
      const time=css.getPropertyValue('--zoom-duration').trim();
      const duration=/^\d+ms$/.test(time)?parseInt(time,10):240;
      const curve=css.getPropertyValue('--zoom-ease').trim();
      const easing=CSS.supports('animation-timing-function',curve)?curve:'ease-out';
      copy.getAnimations().forEach(a=>a.cancel());
      copy.animate([{opacity:.3,transform:'translate('+x*stage.offsetWidth+'px,'+y*stage.offsetHeight+'px) scale('+rect.width/base.width+')'},{opacity:1,transform:'none'}],{duration,easing});
    }
  }
  viewer.onclick=()=>{
    if(automatic && document.body.dataset.target==='web'){
      window.showFrame(Math.min(window.frameIndex+1,window.frameCount-1));
    }else dismiss();
  };
  document.addEventListener('keydown',e=>{
    if(viewer.hidden || !document.querySelector('#overlay').hidden)return;
    if(e.key==='Escape'||!automatic&&['Enter',' ','ArrowRight','ArrowLeft','ArrowUp','ArrowDown','PageUp','PageDown','Home','End','Tab'].includes(e.key)){
      e.stopImmediatePropagation();
      e.preventDefault();
      if(e.key!=='Tab')dismiss();
    }
  },true);
  for(const frame of frames){
    for(const pre of frame.querySelectorAll('.block.code pre')){
      const code=pre.querySelector('code');
      if(!code)continue;
      pre.dataset.label=code.dataset.label||'';
      pre.style.setProperty('--digits',code.style.getPropertyValue('--digits')||'2ch');
      pre.dataset.numbers??=String(config.numbers!==false);
      pre.dataset.wrap??=String(config.wrap!==false);
      if(!window.uzumeStatic && (pre.dataset.copy??String(config.copy!==false))!=='false'){
        const btn=document.createElement('button');
        btn.className='copy-code';
        btn.setAttribute('aria-label','コードをコピー');
        btn.onclick=async()=>{
          try{await navigator.clipboard.writeText(code.textContent.replace(/\n$/,''));btn.dataset.state='完了'}
          catch{btn.dataset.state='コピー不可'}
          setTimeout(()=>delete btn.dataset.state,1500);
        };
        pre.parentElement.append(btn);
      }
    }
    for(const img of frame.querySelectorAll('.block.image img')){
      const block=img.closest('.block');
      const opts={...block.firstElementChild.dataset,...img.dataset};
      img.dataset.decorate=opts.decorate||config.decoration||'none';
      if(opts.crop && opts.crop!=='auto')img.style.objectFit=opts.crop;
      if(opts.position)img.style.objectPosition=opts.position;
      if(opts.width&&/^\d+(%|px)$/.test(opts.width))img.style.width=opts.width;
      const label=opts.caption||img.title;
      if(label){
        img.dataset.caption=label;
        block.dataset.caption=label;
      }
      if(!img.closest('a') && (opts.zoom??String(config.zoom!==false))!=='false' && frame.dataset.layout!=='background'){
        img.tabIndex=0;
        img.dataset.expand='';
        img.setAttribute('role','button');
        img.onclick=()=>expand(img,false);
        img.onkeydown=e=>{
          if(e.key==='Enter'||e.key===' '){e.preventDefault();e.stopPropagation();expand(img,false)}
        };
      }
    }
  }
  let previewScheme;
  function scheme(frame){
    const selected=JSON.parse(frame.dataset.plan).motion.scheme||config.scheme||'light';
    const value=selected==='auto'?(previewScheme ?? (system.matches?'dark':'light')):selected;
    document.body.dataset.scheme=stage.dataset.scheme=value;
  }
  const refreshScheme=()=>scheme(frames[window.frameIndex||0]);
  system.addEventListener('change',refreshScheme);
  window.deckDesign={config,setPreviewScheme(value){
    previewScheme=value;
    refreshScheme();
  },activate(frame){
    dismiss();
    scheme(frame);
    for(const meter of stage.querySelectorAll('.meter uz-spectrogram'))if(meter.ready&&!meter.audio)meter.draw();
    const key=JSON.parse(frame.dataset.plan).motion.zoom;
    if(!key||key==='none')return;
    const img=frame.querySelector('.block.image:not([inert])[data-key="'+key+'"] img');
    if(img)expand(img,true);
  }};
})();
