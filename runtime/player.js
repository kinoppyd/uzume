// Browser adapter for PicoRuby. Layout uses the same virtual canvas on every screen.
const stage = document.querySelector('#stage');
const frames = [...stage.querySelectorAll(':scope > article')];
const routes = frames.map(el => el.dataset.route);
const pages = [...new Set(routes.map(route => route.split('/')[0]))];
window.frameCount = frames.length;
function resize() {
  const side=document.querySelector('#comments[data-mode="side"]');
  const stacked=side && side.offsetWidth===innerWidth;
  const width=innerWidth-(side && !stacked ? side.offsetWidth : 0);
  const height=innerHeight-(stacked ? side.offsetHeight : 0);
  stage.style.top=height/2+'px';
  stage.style.left=width/2+'px';
  const scale = Math.min(width / stage.offsetWidth, height / stage.offsetHeight);
  stage.style.transform = 'scale(' + scale + ')';
}
resize();
addEventListener('resize', resize);
window.showFrame = (index, direct=false) => {
  const prev=window.frameIndex ?? 0;
  const skip=stage.dataset.animating && index>=prev && !direct;
  window.motion.finish();
  if (skip) return;
  const animate=!direct && !window.uzumeStatic && index!==prev &&
    !matchMedia('(prefers-reduced-motion: reduce)').matches;
  const old=animate ? window.motion.snapshot(frames[prev],index) : null;
  if (prev !== index) frames[prev].querySelectorAll('video').forEach(video=>video.pause());
  frames[window.frameIndex ?? 0].hidden = true;
  frames[index].hidden = false;
  window.frameIndex = index;
  window.deckDesign.activate(frames[index],direct);
  window.uzume.activate(frames[index]);
  window.fitFrame(frames[index]);
  const route = routes[index];
  const page = route.split('/')[0];
  const number = pages.indexOf(page) + 1;
  const steps = routes.filter(r => r.startsWith(page+'/'));
  const stepLabel = steps.length > 1 ? '  ·  ' + (steps.indexOf(route)+1) + '/' + steps.length : '';
  document.querySelector('#position').textContent = number + ' / ' + pages.length + stepLabel;
  document.querySelector('#progress').style.width = (index+1)/frames.length*100 + '%';
  document.querySelector('#prev').disabled = index === 0;
  document.querySelector('#next').disabled = index === frames.length - 1;
  window.motion.play(old,frames[index],frames[prev],index<prev);
  // Inline editors render an about:srcdoc document with a separate asset base.
  if (location.protocol !== 'about:') history.replaceState(null, '', '#' + route);
  if (index!==prev) window.dispatchEvent(new CustomEvent('uzume-step',{detail:route}));
};
function restore() {
  const route = location.hash.slice(1) || stage.dataset.initialRoute || '';
  let saved=null;
  try {
    saved=sessionStorage.getItem('uzume:reload');
    sessionStorage.removeItem('uzume:reload');
  } catch { /* Storage may be disabled in embedded decks. */ }
  let index = routes.indexOf(route);
  if (index < 0 && saved !== null && /^\d+$/.test(saved)) index = Math.min(+saved,frames.length-1);
  if (index < 0) index = routes.findIndex(r => r.startsWith(route.split('/')[0]+'/'));
  window.showFrame(Math.max(0,index),true);
}
addEventListener('hashchange', restore);
restore();
const fullscreen=document.querySelector('#fullscreen');
fullscreen.hidden=!document.fullscreenEnabled;
fullscreen.onclick=()=>document.fullscreenElement ? document.exitFullscreen() : document.documentElement.requestFullscreen();
if (document.body.dataset.target==='web') {
  const advance=delta=>window.showFrame(Math.max(0,Math.min(frames.length-1,window.frameIndex+delta)));
  let touch;
  document.addEventListener('touchstart',event=>{
    touch=event.touches.length===1 && !event.target.closest('button,a,video,img[data-expand],#image-zoom,.component,#overlay,input,textarea,select,#comments,#mic-controls')
      ? event.touches[0] : null;
  },{passive:true});
  document.addEventListener('touchend',event=>{
    if (!touch || event.touches.length || window.visualViewport?.scale>1) return;
    const dx=event.changedTouches[0].clientX-touch.clientX;
    const dy=event.changedTouches[0].clientY-touch.clientY;
    touch=null;
    if (Math.abs(dx)>40 && Math.abs(dx)>Math.abs(dy)) advance(dx<0?1:-1);
    else if (Math.hypot(dx,dy)<10) advance(1);
  },{passive:true});
  // Maintain navigation while the VM is loading or unavailable.
  for (const [id,delta] of [['prev',-1],['next',1]]) {
    document.getElementById(id).addEventListener('click',()=>{ if (!stage.dataset.ready) advance(delta); });
  }
  document.addEventListener('keydown',e=>{
    if (stage.dataset.ready || window.uzume.handleKey(e)) return;
    if (['ArrowRight',' ','PageDown','ArrowDown'].includes(e.key)) advance(1);
    if (['ArrowLeft','PageUp','ArrowUp'].includes(e.key)) advance(-1);
  });
}
