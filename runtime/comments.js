(() => {
  const mode=document.querySelector('#comment-mode');
  if (window.uzumeStatic) { mode.hidden=true; return; }
  const live=document.body.dataset.target==='presentation';
  const panel=document.querySelector('#comments');
  const status=document.querySelector('#comment-status');
  const messages=document.querySelector('#messages');
  const records=new Map();
  const lifetime=10000;
  let visible=5, nextRow=0, route, visit, start, timer;
  function enableFlow(){
    const stage=document.querySelector('#stage');
    panel.dataset.flow='';
    panel.style.setProperty('--slide-ratio',stage.offsetWidth/stage.offsetHeight);
    panel.style.setProperty('--comment-duration',lifetime+'ms');
    mode.querySelector('[value=overlay]').textContent='右から左に流す';
    mode.value='overlay';
  }
  function display() {
    panel.dataset.mode=mode.value;
    panel.hidden=mode.value==='off';
    // Switching back to the overlay should not restart a comment's trip.
    if(panel.hasAttribute('data-flow') && mode.value==='overlay'){
      const now=performance.now();
      for(const p of messages.children) p.style.animationDelay=(p.started-now)+'ms';
    }
    resize();
  }
  if(live) enableFlow();
  else mode.value='side';
  mode.onchange=()=>{display();mode.blur()};
  mode.addEventListener('keydown',e=>{if(e.key==='Escape')mode.blur()});
  display();
  function show(row){
    const p=document.createElement('p');
    p.textContent=row.message;
    if(panel.hasAttribute('data-flow')){
      // One slot per visible comment, reused in arrival order.
      p.style.setProperty('--comment-row',nextRow);
      nextRow=(nextRow+1)%visible;
      p.started=performance.now();
    }
    messages.append(p);
    while(messages.childElementCount>visible) messages.firstChild.remove();
    messages.scrollTop=messages.scrollHeight;
    panel.scrollTop=panel.scrollHeight;
    setTimeout(()=>p.remove(),lifetime);
  }
  function replay(){
    clearTimeout(timer);
    const rows=records.get(route)||[];
    let index=0;
    function tick(){
      while(index<rows.length && rows[index].offset_ms<=performance.now()-start) show(rows[index++]);
      if(index<rows.length) timer=setTimeout(tick,Math.max(1,rows[index].offset_ms-(performance.now()-start)));
    }
    tick();
  }
  let socket,config,retry=500,pulse,deadline,closed=false;
  function send(){
    if(socket?.readyState!==WebSocket.OPEN) return;
    const [slide_id,step_id]=route.split('/');
    socket.send(JSON.stringify({slide_id,step_id,visit}));
  }
  function step(next){
    route=next;
    start=performance.now();
    nextRow=0;
    messages.replaceChildren();
    if(live){visit=crypto.randomUUID();send()}
    else replay();
  }
  step(location.hash.slice(1) || document.querySelector('#stage').dataset.initialRoute);
  addEventListener('uzume-step',event=>step(event.detail));
  if(!live){
    // The guide's local posting form uses the live renderer without a room or socket.
    window.uzume.previewComments=()=>{
      enableFlow();
      display();
      return message=>show({message});
    };
    fetch('comments.json').then(res=>res.json()).then(rows=>{
      for(const row of rows){
        const key=row.slide_id+'/'+row.step_id;
        if(!records.has(key)) records.set(key,[]);
        records.get(key).push(row);
      }
      for(const list of records.values()) list.sort((a,b)=>a.offset_ms-b.offset_ms);
      replay();
    }).catch(()=>status.textContent='記録を読み込めません');
    return;
  }
  function reconnect(){
    if(closed) return;
    status.textContent='再接続中';
    setTimeout(connect,retry);
    retry=Math.min(15000,retry*2);
  }
  async function connect(){
    if(closed) return;
    try {
      if(!config){
        const res=await fetch('_live',{headers:{'X-Uzume':'present'}});
        if(!res.ok) return reconnect();
        config=await res.json();
      }
      visible=config.visible;
      socket=new WebSocket(config.socket,['uzume',config.token]);
      socket.onopen=()=>{
        send();
        pulse=setInterval(()=>{
          if(socket.readyState!==WebSocket.OPEN) return;
          socket.send('ping');
          deadline=setTimeout(()=>socket.close(4000),5000);
        },10000);
      };
      socket.onmessage=({data})=>{
        if(data==='pong') return clearTimeout(deadline);
        if(data==='ready'){status.textContent="接続済み";retry=500;return}
        const row=JSON.parse(data);
        if(row.slide_id+'/'+row.step_id===route) show(row);
      };
      socket.onclose=event=>{
        clearInterval(pulse);
        clearTimeout(deadline);
        if(event.code===1000){closed=true;status.textContent='終了'}
        else reconnect();
      };
    } catch { reconnect(); }
  }
  addEventListener('pagehide',()=>{closed=true;socket?.close()});
  status.textContent='接続待ち';
  connect();
})();
