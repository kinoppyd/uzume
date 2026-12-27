(() => {
  // The frame HTML contains placeholders. Start only on first appearance.
  class RubyPanel extends HTMLElement {
    start() {
      this.ready = false;
      this.status.textContent = '起動中…';
      const vm = this.vm = new Worker('worker.js?type='+this.kind, {type:'module'});
      vm.onmessage = ({data}) => {
        if (this.vm !== vm) return;
        if (data.type === 'paused') {
          if (this.paused) clearTimeout(this.watchdog);
        } else if (data.type === 'ready') {
          this.ready = true;
          clearTimeout(this.watchdog);
          this.onReady();
        } else this.receive(data);
      };
      vm.onerror = e => {
        if (this.vm === vm) this.fail(e.message || '起動エラー');
      };
      this.watch(10000);
    }
    watch(ms) {
      clearTimeout(this.watchdog);
      this.watchdog = setTimeout(()=>this.fail('応答なし。再起動してください'),ms);
    }
    fail(message) {
      this.dispose();
      this.status.textContent = message;
    }
    pause() {
      if (this.vm) {
        this.vm.postMessage({type:'pause'});
        // A stuck evaluation might never acknowledge the pause.
        this.watch(10000);
      }
    }
    resume() {
      clearTimeout(this.watchdog);
      this.vm?.postMessage({type:'resume'});
      if (this.vm && (!this.ready || this.busy)) this.watch(10000);
    }
    dispose() {
      clearTimeout(this.watchdog);
      this.vm?.terminate();
      this.vm = null;
      this.ready = false;
    }
    input(value) {
      this.vm.postMessage({type:'input',value});
    }
  }

  const historyEntries=[];
  const config=window.deckDesign.config;
  const prompt=config.prompt||'picoruby>', continuation=config.continuation||'|';
  const decoder=new TextDecoder();
  function highlight(node,text,spans){
    if(!spans?.length){node.textContent=text;return}
    const bytes=new TextEncoder().encode(text);
    const fragment=document.createDocumentFragment();
    let pos=0;
    for(const [start,end,kind] of spans){
      if(start<pos||end>bytes.length||end<=start)continue;
      if(start>pos)fragment.append(decoder.decode(bytes.subarray(pos,start)));
      const token=document.createElement('span');
      token.className='tok-'+kind;
      token.textContent=decoder.decode(bytes.subarray(start,end));
      fragment.append(token);
      pos=end;
    }
    fragment.append(decoder.decode(bytes.subarray(pos)));
    node.replaceChildren(fragment);
  }
  function queryFor(before){
    const match=before.match(/(?:("[^"\n]*"|'[^'\n]*'|\[[^\]\n]*\]|\{[^}\n]*\}|\d+(?:\.\d+)?|[A-Za-z_]\w*)\.(\w*)|\b([A-Za-z_]\w+))$/);
    if(!match)return null;
    const raw=match[1]||'';
    const receiver=/^['"]/.test(raw)?':string':raw.startsWith('[')?':array':raw.startsWith('{')?':hash':
      /^\d/.test(raw)?(raw.includes('.')?':float':':integer'):raw;
    return {receiver,prefix:match[2]??match[3]};
  }

  class RubyConsole extends RubyPanel {
    constructor(){
      super();
      this.kind='irb';
      this.editId=0;
      this.follow=true;
      this.cursor=null;
    }
    init(inputMode){
      this.dataset.input=inputMode||config['irb-input']||'terminal';
      this.terminal=this.dataset.input==='terminal';
      this.innerHTML=`
        <header><b>PicoRuby <span>IRB</span></b><small role="status"></small>
          <span class="warning" hidden>⚠</span>
          <div class="toolbar">
            <button class="clear" title="Ctrl + L">クリア</button>
            <button class="expand">拡大</button>
            <button class="reset">再起動</button>
          </div>
        </header>
        <div class="log" role="log" aria-label="実行結果"></div>
        <div class="examples" role="group" aria-label="原稿からコードを挿入" hidden></div>
        <div class="prompt">
          <div class="prefix" aria-hidden="true"></div>
          <div class="edit-box"><div class="mirror" aria-hidden="true"></div>
            <textarea rows="1" spellcheck="false" autocapitalize="off" autocomplete="off"
              aria-label="Rubyコード" maxlength="4096" placeholder="1 + 2"></textarea>
          </div><button class="run">実行 ↵</button>
        </div>
        <div class="hint">Shift + Enter で改行　·　Esc で戻る</div>
        <div class="completion" hidden><div role="listbox"></div><div class="signature"></div></div>`;
      const find=s=>this.querySelector(s);
      this.status=find('small');
      this.log=find('.log');
      this.editor=find('textarea');
      this.run=find('.run');
      this.mirror=find('.mirror');
      this.gutter=find('.prefix');
      this.menu=find('.completion');
      this.warning=find('.warning');
      this.viewport=this.log;
      if(this.terminal){
        // Keep the live prompt out of the ARIA log so output can be copied or cleared independently.
        const screen=document.createElement('div');
        screen.className='screen';
        this.log.before(screen);
        screen.append(this.log,find('.prompt'));
        this.viewport=screen;
        this.run.hidden=true;
        this.editor.placeholder=' ';
        this.editor.setAttribute('aria-label','Rubyコード（Enter で実行、Shift + Enter で改行）');
        screen.onclick=e=>{
          if(e.target.closest('textarea,button,details,a')||!window.getSelection().isCollapsed)return;
          this.focusInput();
        };
        this.editor.onfocus=()=>this.scrollToPrompt();
      }
      this.viewport.onscroll=()=>{
        const {scrollHeight,scrollTop,clientHeight}=this.viewport;
        this.follow=scrollHeight-scrollTop-clientHeight<4;
        if(this.terminal && !this.follow)this.hideMenu();
      };
      this.run.onclick=()=>this.submit();
      find('.clear').onclick=()=>this.clear();
      find('.expand').onclick=()=>{
        const full=this.classList.toggle('large');
        find('.expand').textContent=full?'縮小':'拡大';
        this.focusInput();
      };
      find('.reset').onclick=()=>this.restart();
      this.editor.oninput=event=>{this.cursor=null;this.edit(!event.isComposing)};
      this.editor.onbeforeinput=event=>{
        // An Enter awaiting analysis must precede the next typed character.
        if(this.pendingEnter && event.inputType==='insertText' && !event.isComposing){
          event.preventDefault();
          this.queue=(this.queue||'')+event.data;
        }
      };
      this.editor.oncompositionend=()=>this.edit();
      this.editor.onclick=()=>this.edit();
      this.editor.onscroll=()=>this.scrollEditor();
      this.editor.onblur=()=>this.hideMenu();
      this.editor.onkeydown=e=>this.key(e);
      this.editor.disabled=this.run.disabled=true;
      this.edit(false);
      if(window.uzumeStatic)this.onReady();else this.start();
    }
    setState(state,label){
      this.dataset.state=state;
      this.status.textContent=label;
      this.status.title=label;
    }
    start(){
      this.log.replaceChildren();
      this.warning.hidden=true;
      this.warning.title='';
      this.setState('boot','起動中…');
      // Allow typing as soon as the terminal opens, even while WASM is loading.
      if(this.terminal)this.editor.disabled=false;
      super.start();
    }
    restart(){
      this.dispose();
      this.wantsFocus=true;
      this.start();
    }
    fail(message){
      this.dispose();
      this.setState('failed','異常終了');
      const details=document.createElement('details');
      details.innerHTML='<summary>詳細情報</summary>';
      details.append(String(message));
      const retry=document.createElement('button');
      retry.textContent='再試行';
      retry.onclick=()=>this.restart();
      this.print('exception','PicoRuby の起動または実行に失敗しました');
      this.log.append(details,retry);
    }
    onReady(){
      if(!this.busy)this.log.replaceChildren();
      clearInterval(this.elapsed);
      this.busy=this.editor.disabled=this.run.disabled=false;
      this.setState('idle','待機中');
      if(this.wantsFocus && this.isConnected)this.focusInput();
      this.wantsFocus=false;
      if(this.editor.value){
        const pending=this.isConnected && this.pendingEnter;
        this.edit();
        this.pendingEnter=pending;
      }
    }
    dispose(){
      super.dispose();
      clearInterval(this.elapsed);
      this.busy=false;
      this.pendingEnter=false;
      this.queue='';
      this.run.disabled=this.editor.disabled=true;
      this.hideMenu();
    }
    clear(){
      this.log.replaceChildren();
      this.follow=true;
      this.focusInput();
    }
    focusInput(){
      if(this.editor.disabled)this.wantsFocus=true;
      else {
        this.editor.focus({preventScroll:true});
        if(this.terminal)this.scrollToPrompt();
      }
    }
    scrollToPrompt(){
      this.viewport.scrollTop=this.viewport.scrollHeight;
      this.follow=true;
    }
    print(type,text){
      const row=document.createElement('div');
      row.className=type;
      row.textContent=text;
      this.log.append(row);
      if(this.follow)this.scrollToPrompt();
      return row;
    }
    scrollEditor(){
      this.mirror.scrollTop=this.gutter.scrollTop=this.editor.scrollTop;
      this.mirror.scrollLeft=this.editor.scrollLeft;
    }
    edit(complete=true){
      const el=this.editor;
      const id=++this.editId;
      this.hideMenu();
      this.analysis=null;
      this.pendingEnter=false;
      this.mirror.textContent=el.value+'\n';
      const lines=el.value.split('\n');
      this.gutter.textContent=[prompt,...lines.slice(1).map(()=>continuation)].join('\n')+'\n';
      const lineHeight=parseFloat(getComputedStyle(el).lineHeight);
      const limit=this.terminal ? Math.max(lineHeight,this.viewport.clientHeight-32) : 4*lineHeight;
      el.style.height='auto';
      el.style.height=Math.min(limit,Math.max(lineHeight,el.scrollHeight))+'px';
      this.gutter.style.height=el.style.height;
      this.scrollEditor();
      if(this.terminal && document.activeElement===el)this.scrollToPrompt();
      if(!this.ready||this.busy||!el.value)return;
      const before=el.value.slice(0,el.selectionStart);
      this.query=complete&&document.activeElement===el&&el.selectionStart===el.selectionEnd?queryFor(before):null;
      this.vm.postMessage({type:'edit',value:el.value,query:this.query,id});
    }
    hideMenu(){
      this.menu.hidden=true;
      this.editor.setAttribute('aria-expanded','false');
      this.selected=-1;
      this.query=null;
    }
    showChoices(items){
      if(!this.query||!items.length||document.activeElement!==this.editor)return;
      this.items=items;
      this.selected=-1;
      const scale=this.getBoundingClientRect().width/this.offsetWidth||1;
      const height=42;
      const y=(this.editor.getBoundingClientRect().top-this.getBoundingClientRect().top)/scale+
        (this.editor.value.slice(0,this.editor.selectionStart).split('\n').length-1)*parseFloat(getComputedStyle(this.editor).lineHeight)-this.editor.scrollTop;
      const below=this.clientHeight-y-50;
      const up=y>below;
      this.limit=Math.min(8,items.length,Math.max(1,Math.floor((Math.max(y,below)-96)/height)));
      const list=this.menu.firstChild;
      list.replaceChildren();
      list.style.maxHeight=height*this.limit+'px';
      items.forEach(([name],index)=>{
        const option=document.createElement('button');
        option.type='button';
        option.role='option';
        option.tabIndex=-1;
        option.textContent=name;
        option.onpointerdown=e=>{e.preventDefault();this.accept(index)};
        list.append(option);
      });
      this.menu.hidden=false;
      this.editor.setAttribute('aria-expanded','true');
      this.menu.style.bottom=up?(this.clientHeight-y+4)+'px':'auto';
      this.menu.style.top=up?'auto':(y+50)+'px';
      const col=this.editor.value.slice(0,this.editor.selectionStart).split('\n').pop().length;
      this.menu.style.left=Math.max(8,Math.min(this.clientWidth-this.menu.offsetWidth-8,
        this.editor.parentNode.offsetLeft+col*18-this.editor.scrollLeft))+'px';
      this.select(-1);
    }
    select(index){
      this.selected=index;
      const list=this.menu.firstChild;
      [...list.children].forEach((el,i)=>el.setAttribute('aria-selected',String(i===index)));
      const k=Math.max(0,index);
      if(k*42<list.scrollTop)list.scrollTop=k*42;
      if((k+1)*42>list.scrollTop+list.clientHeight)list.scrollTop=(k+1)*42-list.clientHeight;
      const [,name,sig]=this.items[k];
      this.menu.lastChild.textContent=[name,sig].filter(Boolean).join('  ');
    }
    accept(index){
      const el=this.editor;
      el.setRangeText(this.items[index][0],el.selectionStart-this.query.prefix.length,el.selectionEnd,'end');
      this.edit(false);
    }
    key(e){
      if(e.isComposing||e.keyCode===229)return;
      const el=this.editor, key=e.key;
      if(e.ctrlKey&&key.toLowerCase()==='l'){e.preventDefault();this.clear();return}
      if(key==='Enter'&&(e.ctrlKey||e.metaKey)){
        e.preventDefault();
        if(!this.ready && el.value.trim())this.pendingEnter='force';
        else this.submit();
        return;
      }
      if(!this.menu.hidden){
        if(key==='Escape'){e.preventDefault();e.stopPropagation();this.hideMenu();return}
        if(key==='Tab'||key==='Enter'&&this.selected>=0&&!e.shiftKey){
          e.preventDefault();this.accept(Math.max(0,this.selected));return;
        }
        if(key==='ArrowDown'||key==='ArrowUp'){
          e.preventDefault();
          this.select(key==='ArrowDown'?(this.selected+1)%this.items.length:
            this.selected<=0?this.items.length-1:this.selected-1);
          return;
        }
      }
      if(key==='Enter'){
        e.preventDefault();
        if(e.shiftKey){this.newline();return}
        if(el.value.trim()&&!this.analysis&&!this.busy){this.pendingEnter=true;return}
        this.enter();
      }else if(['ArrowUp','ArrowDown'].includes(key)&&!e.shiftKey){
        const up=key==='ArrowUp';
        if((up?el.value.slice(0,el.selectionStart):el.value.slice(el.selectionEnd)).includes('\n'))return;
        e.preventDefault();
        if(this.cursor==null){this.draft=el.value;this.cursor=historyEntries.length}
        this.cursor=Math.min(historyEntries.length,Math.max(0,this.cursor+(up?-1:1)));
        el.value=historyEntries[this.cursor]??this.draft;
        const pos=up?0:el.value.length;
        el.setSelectionRange(pos,pos);
        this.edit(false);
      }else if(['ArrowLeft','ArrowRight','Home','End'].includes(key))this.hideMenu();
    }
    enter(){
      const queued=this.queue;
      this.queue='';
      if(this.analysis?.open && this.pendingEnter!=='force')this.newline();else this.submit();
      if(queued){
        this.editor.setRangeText(queued,this.editor.selectionStart,this.editor.selectionEnd,'end');
        this.edit();
      }
    }
    newline(){
      const el=this.editor;
      const line=el.value.slice(0,el.selectionStart).split('\n').pop();
      const indent=this.analysis?.indent??line.match(/^ */)[0].length;
      const available=el.maxLength-el.value.length+el.selectionEnd-el.selectionStart;
      if(available<1)return;
      el.setRangeText('\n'+' '.repeat(Math.min(indent,128,available-1)),el.selectionStart,el.selectionEnd,'end');
      this.edit(false);
      el.scrollTop=el.scrollHeight;
    }
    submit(){
      const source=this.editor.value;
      if(!this.ready||this.busy||!source.trim())return;
      if(source.length>this.editor.maxLength){this.print('exception','入力上限は4096文字です');return}
      this.busy=this.run.disabled=true;
      this.follow=true;
      this.setState('running','実行中…');
      const start=Date.now();
      this.elapsed=setInterval(()=>{this.status.textContent='実行中 '+Math.floor((Date.now()-start)/1000)+'s'},1000);
      historyEntries.push(source);
      this.cursor=null;
      this.command=this.print('command',source);
      this.command.dataset.prompt=prompt;
      this.command.style.setProperty('--prompt-size',(prompt.length+1)+'ch');
      this.editor.value='';
      this.edit(false);
      this.focusInput();
      this.watch(10000);
      this.vm.postMessage({type:'input',value:source,columns:Math.max(12,Math.floor(this.log.clientWidth/18)-4)});
    }
    receive({type,value,id,spans}){
      if(type==='boot'){
        const last=this.log.lastElementChild;
        if(last?.classList.contains('boot'))last.append(' OK');
        this.print('boot',value);
      }
      if(type==='warning'){
        const last=this.log.lastElementChild;
        if(last?.classList.contains('boot')){last.className='stderr';last.append(' FAILED')}
        this.warning.hidden=false;
        this.warning.title+=' '+value+' 無効';
        this.warning.setAttribute('aria-label',this.warning.title);
      }
      if(type==='analysis'&&id===this.editId){
        const el=this.editor;
        this.analysis=value;
        const before=el.value.slice(0,el.selectionStart);
        const line=before.split('\n').pop();
        const depth=value.lines?.[before.split('\n').length];
        if(depth!=null&&/^ +(end|else|elsif|when|rescue|ensure|[}\])])$/.test(line)&&line.match(/^ */)[0].length>depth*2){
          const enter=this.pendingEnter;
          el.setRangeText(' '.repeat(depth*2)+line.trimStart(),before.length-line.length,before.length,'end');
          this.edit(false);
          this.pendingEnter=enter;
          return;
        }
        highlight(this.mirror,el.value+'\n',value.spans);
        this.scrollEditor();
        if(this.pendingEnter)this.enter();
      }
      if(type==='choices'&&id===this.editId)this.showChoices(value);
      if(type==='source'){
        highlight(this.command,value,spans);
        if(value.includes('\n')){
          // Continuation marks are generated content and never enter a copy.
          const walker=document.createTreeWalker(this.command,NodeFilter.SHOW_TEXT);
          const parts=[];
          while(walker.nextNode())if(walker.currentNode.data.includes('\n'))parts.push(walker.currentNode);
          for(const part of parts){
            const nodes=[];
            for(const [i,line] of part.data.split('\n').entries()){
              if(i){
                const mark=document.createElement('b');
                mark.dataset.continuation=continuation;
                nodes.push('\n',mark);
              }
              nodes.push(line);
            }
            part.replaceWith(...nodes);
          }
        }
      }
      if(type==='print'||type==='stderr')this.print(type,value);
      if(type==='result'||type==='exception'){
        if(type==='result'){
          const row=this.print('result','');
          highlight(row,value,spans);
          row.prepend('⇒ ');
        }else{
          const [message,...trace]=value.split('\n');
          const row=this.print('exception','');
          const title=document.createElement('strong');
          title.textContent=message.split(':')[0];
          row.append(title,message.slice(title.textContent.length));
          if(trace.join(''))this.print('trace',trace.join('\n'));
        }
        if(this.follow)this.scrollToPrompt();
        clearTimeout(this.watchdog);
        this.onReady();
      }
    }
    setExamples(sources) {
      const bar = this.querySelector('.examples');
      bar.replaceChildren();
      bar.hidden = !sources.length;
      if (!sources.length) return;
      const label = document.createElement('span');
      label.textContent = '挿入';
      bar.append(label);
      for (const source of sources) {
        const button = document.createElement('button');
        button.type = 'button';
        button.textContent = button.title = source;
        button.onclick = ()=>{
          const input = this.editor;
          if (input.value.length - (input.selectionEnd - input.selectionStart) + source.length > input.maxLength) {
            this.print('exception','挿入すると入力欄の上限を超えます');
          } else {
            input.setRangeText(source, input.selectionStart, input.selectionEnd, 'end');
          }
          this.focusInput();
          this.edit(false);
        };
        bar.append(button);
      }
    }
  }
  customElements.define('uz-irb',RubyConsole);

  // Include pending permission requests so stopping a deck also cancels a late grant.
  const mics = new Set();
  const micControls = document.querySelector('#mic-controls');
  const stopMics = document.querySelector('#stop-mics');
  const micNotice = document.querySelector('#mic-notice');
  let noticeTimer;
  function notifyMic(message) {
    clearTimeout(noticeTimer);
    micNotice.textContent = message;
    noticeTimer = setTimeout(()=>micNotice.textContent='',2200);
  }
  function updateMicControls() {
    // A single visible meter already indicates activity. Keep other inputs discoverable.
    const active = [...mics].filter(mic=>mic.stream);
    micControls.hidden = !active.length || (active.length===1 && active[0].footer && active[0].canvas.getClientRects().length>0);
    if (micControls.hidden) micControls.open = false;
  }
  stopMics.onclick = () => {
    if (!mics.size) return;
    mics.forEach(mic=>mic.stop());
    notifyMic('マイクをすべて停止しました');
  };
  class Spectrogram extends RubyPanel {
    constructor() {
      super();
      this.kind = 'spectrogram';
      this.request = 0;
    }
    init() {
      this.innerHTML = `
        <header><small></small><button disabled>マイクを開始</button></header>
        <div class="plot"><canvas width="960" height="240" aria-label="音声の周波数スペクトラム"></canvas></div>`;
      this.status = this.querySelector('small');
      this.button = this.querySelector('button');
      this.canvas = this.querySelector('canvas');
      this.footer = this.closest('.meter');
      if (this.footer) {
        this.querySelector('header').hidden = true;
        this.canvas.width = 1920;
        this.canvas.height = 48;
        if (document.body.dataset.target==='web' && !window.uzumeStatic) {
          // A native button keeps taps on the meter out of the deck's touch navigation.
          this.canvas.replaceWith(this.button);
          this.button.replaceChildren(this.canvas);
          this.button.setAttribute('aria-keyshortcuts',this.footer.dataset.trigger);
          this.setAction('マイクを開始');
        }
      }
      this.ctx = this.canvas.getContext('2d');
      this.button.onclick = () => {
        if (!this.vm) {
          this.button.disabled = true;
          this.start();
        } else if (this.audio) this.stop();
        else this.listen();
      };
      if (window.uzumeStatic) this.onReady(); else this.start();
    }
    setAction(label) {
      if (this.footer) {
        this.button.setAttribute('aria-label',label+'（'+this.footer.dataset.trigger.toUpperCase()+'）');
      } else this.button.textContent = label;
    }
    fail(message) {
      super.fail(message);
      if (this.footer) notifyMic(message);
    }
    focusInput() { this.button.focus({preventScroll:true}); }
    onReady() {
      this.button.disabled = false;
      this.bars=this.peaks=null;
      this.draw();
      this.setAction('マイクを開始');
      this.status.textContent = '停止中';
      this.removeAttribute('data-active');
    }
    async listen() {
      const ticket = ++this.request;
      try {
        if (!navigator.mediaDevices?.getUserMedia) throw Error('マイクにはlocalhostまたはHTTPSが必要です');
        this.status.textContent = '許可を待っています';
        this.setAction('キャンセル');
        const audio = this.audio = new AudioContext();
        mics.add(this);
        await audio.resume();
        if (ticket !== this.request) return;
        const stream = await navigator.mediaDevices.getUserMedia({audio:true});
        if (ticket !== this.request) {
          stream.getTracks().forEach(track=>track.stop());
          return;
        }
        this.stream = stream;
        stream.getAudioTracks()[0].onended = ()=>this.stop();
        const analyser = audio.createAnalyser();
        analyser.fftSize = 2048;
        analyser.smoothingTimeConstant = 0.55;
        audio.createMediaStreamSource(stream).connect(analyser);
        const bins = new Uint8Array(256);
        this.setAction(this.footer?'マイクを停止':'停止');
        this.status.textContent = '入力中';
        this.dataset.active='';
        updateMicControls();
        if (this.footer) notifyMic('マイクを開始しました');
        this.interval = setInterval(()=>{
          if (this.pending) return;
          analyser.getByteFrequencyData(bins);
          this.pending = true;
          this.watch(5000);
          this.input(bins);
        },50);
      } catch(e) {
        if (ticket !== this.request) return;
        this.stop();
        this.status.textContent = e.name==='NotAllowedError'?'マイクの許可が必要です':e.message;
        if (this.footer) notifyMic(this.status.textContent);
        else this.button.title=this.status.textContent;
      }
    }
    receive({type,value}) {
      if (type !== 'spectrum' || !this.pending) return;
      this.pending=false;
      clearTimeout(this.watchdog);
      this.draw(value.split(',').map(Number));
    }
    draw(levels=Array(32).fill(0)){
      const style=getComputedStyle(this);
      const accent=style.getPropertyValue('--accent').trim() || '#cc342d';
      const led=style.getPropertyValue('--spectrum-mode').trim()==='led';
      const {width,height}=this.canvas;
      const ctx=this.ctx;
      ctx.clearRect(0,0,width,height);
      const still=matchMedia('(prefers-reduced-motion: reduce)').matches;
      this.peaks??=Array(levels.length).fill(0);
      this.bars??=Array(levels.length).fill(0);
      levels.forEach((v,i)=>{
        const power=Math.max(0,(v-22)/233);
        const h=this.bars[i]=still?Math.round(power*8)/8:Math.max(power,this.bars[i]*.83-.006);
        this.peaks[i]=still?0:Math.max(h,this.peaks[i]-.036,0);
      });
      if(led){
        const gradient=ctx.createLinearGradient(0,height,0,0);
        gradient.addColorStop(0,accent);
        gradient.addColorStop(1,'#ffa889');
        ctx.fillStyle=gradient;
      }else ctx.fillStyle=accent;
      if(this.footer)this.drawFooter(led);
      else this.drawPanel(led,accent);
      ctx.globalAlpha=1;
    }
    drawFooter(led){
      const {width,height}=this.canvas;
      const ctx=this.ctx;
      // Interpolate only the display so the 32 measured bands stay thin across the stage.
      const subdivisions=led?3:6;
      const count=(this.bars.length-1)*subdivisions+1;
      const gap=4, step=(width+gap)/count, w=step-gap;
      const rows=Math.floor((height-4)/6);
      const sample=(values,band,t)=>t ? values[band]*(1-t)+values[band+1]*t : values[band];
      for(let i=0;i<count;i++){
        const x=i*step;
        const band=Math.floor(i/subdivisions), t=(i%subdivisions)/subdivisions;
        const h=sample(this.bars,band,t), peak=sample(this.peaks,band,t);
        ctx.globalAlpha=h>.015 || this.stream ? 1 : .35;
        if(led){
          for(let k=0;k<=Math.round(h*rows);k++)ctx.fillRect(x,height-4-k*6,w,4);
          if(peak>h+.06)ctx.fillRect(x,height-4-Math.round(peak*rows)*6,w,4);
        }else{
          const size=4+h*(height-4);
          ctx.beginPath();
          ctx.roundRect(x,height-size,w,size,[w/2,w/2,0,0]);
          ctx.fill();
          if(peak>h+.05)ctx.fillRect(x,(1-peak)*(height-4),w,2);
        }
      }
    }
    drawPanel(led,accent){
      const {width,height}=this.canvas;
      const ctx=this.ctx;
      const step=width/this.bars.length, w=step*(led ? .64 : .32);
      this.bars.forEach((h,i)=>{
        const x=step*(i+.5);
        const peak=this.peaks[i];
        ctx.globalAlpha=h>.015?1:.35;
        const y=height-9;
        if(led){
          const count=Math.floor(h*18);
          for(let k=0;k<=count;k++)ctx.fillRect(x-w/2,y-k*12,w,8);
          if(peak>h+.06)ctx.fillRect(x-w/2,y-Math.round(peak*18)*12,w,6);
        }else{
          ctx.lineWidth=w;ctx.strokeStyle=accent;ctx.lineCap='round';
          ctx.beginPath();ctx.moveTo(x,y);ctx.lineTo(x,y-h*210-.1);ctx.stroke();
          if(peak>h+.05){ctx.beginPath();ctx.arc(x,y-peak*210,3.5,0,Math.PI*2);ctx.fill()}
        }
      });
    }
    stop() {
      ++this.request;
      clearInterval(this.interval);
      this.pending = false;
      if (this.ready) clearTimeout(this.watchdog);
      if (this.footer && this.stream) notifyMic('マイクを停止しました');
      this.stream?.getTracks().forEach(track=>{track.onended=null; track.stop()});
      this.stream = null;
      if (mics.delete(this)) updateMicControls();
      this.audio?.close();
      this.audio = null;
      if (this.ready) this.onReady();
    }
    pause() { this.stop(); super.pause(); }
    dispose() {
      this.stop();
      super.dispose();
      this.setAction('再起動');
      this.button.disabled = false;
    }
  }
  customElements.define('uz-spectrogram',Spectrogram);

  const overlay = document.querySelector('#overlay');
  const panel = document.querySelector('#panel');
  const launchers = [...document.querySelectorAll('.launcher')];
  const locals = new Map();
  let opened;
  function mount(holder, registry, key, target) {
    let view = registry.get(key);
    if (!view) {
      view = document.createElement('uz-'+holder.dataset.uzume);
      registry.set(key,view);
      target.append(view);
      view.life = holder.dataset.life;
      view.init(holder.dataset.input);
    } else {
      target.append(view);
      if (view.paused) view.resume();
      view.paused = false;
    }
    return view;
  }
  function leave(registry,key,view) {
    if(view.kind==='irb')view.hideMenu();
    if (view.life==='destroy') {
      view.dispose();
      registry.delete(key);
    } else if (view.life==='suspend') {
      view.pause();
      view.paused = true;
    } else if (view.kind==='spectrogram' && !view.stream) view.stop();
    view.remove();
  }
  // Snapshot before code morphs add temporary spans. Reserved blocks stay hidden.
  const examples = new Map();
  function activate(frame) {
    examples.clear();
    for (const pre of frame.querySelectorAll('pre[data-irb],pre[data-irb-lines]')) {
      if (pre.closest('.block[inert]')) continue;
      const trigger = (pre.dataset.irb ?? pre.dataset.irbLines).toLowerCase();
      const code = pre.querySelector('code')?.textContent.replace(/\n$/, '');
      if (!code) continue;
      const sources = examples.get(trigger) || [];
      for (const part of pre.hasAttribute('data-irb-lines') ? code.split('\n') : [code]) {
        if (part.trim()) sources.push(part);
      }
      examples.set(trigger, sources);
    }
    if (opened) globals.get(opened).setExamples?.(examples.get(opened) || []);
    const page = frame.dataset.route.split('/')[0];
    const targets = new Map();
    for (const holder of frame.querySelectorAll('.component > [data-uzume]')) {
      if (holder.closest('[inert]')) continue;
      const key = [page,holder.parentElement.dataset.key,holder.dataset.uzume,holder.dataset.life,holder.dataset.input].join('/');
      targets.set(key,holder);
    }
    for (const [key,view] of locals) {
      if (view.isConnected && !targets.has(key)) leave(locals,key,view);
    }
    for (const [key,holder] of targets) mount(holder,locals,key,holder);
    if (mics.size) updateMicControls();
  }
  const meters=[...document.querySelectorAll('footer .meter')];
  const globals = new Map();
  for(const holder of meters) mount(holder,globals,holder.dataset.trigger,holder);
  function close() {
    if (opened) leave(globals,opened,globals.get(opened));
    opened = null;
    overlay.hidden = true;
    stageContent(false);
    document.activeElement.blur();
  }
  function stageContent(inert) {
    document.querySelectorAll('#stage > article, #stage > footer').forEach(el=>el.inert=inert);
  }
  function open(button) {
    if (opened) close();
    opened = button.dataset.trigger;
    overlay.hidden = false;
    stageContent(true);
    const view = mount(button,globals,opened,panel);
    view.setExamples?.(examples.get(opened) || []);
    view.focusInput();
  }
  for (const button of launchers) button.onclick = ()=>open(button);
  document.querySelector('#dismiss').onclick = close;
  overlay.onclick = e=>{ if (e.target===overlay) close(); };
  function handleKey(e) {
    if (e.shiftKey && e.key.toLowerCase()==='m' && !e.ctrlKey && !e.altKey && !e.metaKey && !e.isComposing &&
        !e.target.closest?.('input,textarea,select,[contenteditable]')) {
      e.preventDefault();
      if (!e.repeat) stopMics.click();
      return true;
    }
    const control=e.target.closest?.('.meter button,#mic-controls button,#mic-controls summary');
    if (control && e.key==='Escape') {
      micControls.open=false;
      document.activeElement.blur();
      return true;
    }
    if (control && (e.key===' ' || e.key==='Enter')) {
      if (e.repeat) e.preventDefault();
      return true;
    }
    const interactive = opened || (!control && e.target.closest?.('uz-irb,uz-spectrogram,video,input,textarea,select,[contenteditable]'));
    if (interactive) {
      if (e.key==='Escape' && !e.isComposing) {
        e.preventDefault();
        if (opened) close();
        else document.activeElement.blur();
      }
      return true;
    }
    if (e.ctrlKey || e.altKey || e.metaKey || e.isComposing) return true;
    const meter=meters.find(el=>el.dataset.trigger===e.key.toLowerCase());
    if(meter){e.preventDefault();if(!e.repeat)meter.querySelector('button').click();return true}
    const launcher = launchers.find(b=>b.dataset.trigger===e.key.toLowerCase());
    if (!launcher) return false;
    e.preventDefault();
    open(launcher);
    return true;
  }
  window.uzume = {activate,handleKey};
  addEventListener('pagehide',()=>{
    for (const view of [...globals.values(),...locals.values()]) view.dispose();
  });
  addEventListener('pageshow',event=>{if (event.persisted) location.reload();});
})();
