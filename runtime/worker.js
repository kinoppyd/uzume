import create from './picoruby.js';

const kind=new URL(self.location.href).searchParams.get('type');
if(!['irb','spectrogram'].includes(kind))throw Error('Unknown component');
let input='', lines=0, timer, analyze, signatures={}, locals=[], pendingQuery, requested;
const send=(type,value,extra={})=>postMessage({type,value,...extra});
self.unavailable=value=>send('warning',value);
self.readInput=()=>{const source=input;input='';return source};
self.nextQuery=()=>{
  if(!pendingQuery)return '';
  requested=pendingQuery;
  pendingQuery=null;
  return JSON.stringify([requested.receiver,requested.prefix]);
};
self.candidates=(json,error)=>{
  if(error)self.unavailable('補完');
  const items=JSON.parse(json).map(([name,id,args])=>[name,id,Object.hasOwn(signatures,id)?signatures[id]:args]);
  send('choices',items,{id:requested.id});
};
function parse(text){
  if(!analyze)return {};
  try{return analyze(text,locals)}
  catch(e){self.unavailable('色分け・字下げ');analyze=null;return {}}
}
self.reply=(type,value,meta)=>{
  if(type==='spectrum'){send(type,value,{peak:meta});return}
  // Property transfer preserves multiline values through the PicoRuby JS bridge.
  const text=String(self.consoleOutput);
  self.consoleOutput=null;
  try{locals=JSON.parse(meta)}catch{locals=[]}
  send(type,text,{spans:type==='result'&&text.length<16384?parse(text).spans:null});
};
function output(line,type='print'){
  if(++lines<=100)send(type,line.slice(0,2048));
  if(lines===101)send('print','… 出力を省略しました');
}
function optional(task){
  let timeout;
  const deadline=new Promise((_,reject)=>{timeout=setTimeout(()=>reject(Error('timeout')),3500)});
  return Promise.race([task,deadline]).finally(()=>clearTimeout(timeout));
}
async function loadTools(){
  try{
    send('boot','Loading Prism…');
    analyze=await optional(import('./assistant.js').then(mod=>mod.setup()));
  }catch(e){self.unavailable('色分け・字下げ');console.warn('IRB: '+String(e))}
  try{
    send('boot','Loading signatures…');
    signatures=await optional(fetch(new URL('signatures.json',import.meta.url)).then(res=>{
      if(!res.ok)throw Error('RBS');
      return res.json();
    }));
    if(!signatures||typeof signatures!=='object')throw Error('RBS');
  }catch{signatures={};self.unavailable('RBS')}
}
self.booted=()=>send('ready');
send('boot','Initializing PicoRuby.wasm…');
const vm=await create({print:line=>output(line),printErr:line=>output(line,'stderr')});
if(vm._picorb_init()!==0)throw Error('PicoRuby init failed');
if(kind==='irb')await loadTools();
const response=await fetch(new URL(kind+'.rb',import.meta.url));
if(!response.ok)throw Error('Ruby source missing');
if(vm.ccall('picorb_create_task','number',['string'],[await response.text()])!==0)
  throw Error('PicoRuby task creation failed');

function resume(){
  clearInterval(timer);
  timer=setInterval(()=>{
    vm._mrb_tick_wasm();
    for(let i=0;i<12;i++)if(vm._mrb_run_step_status()<=0)break;
  },4);
}
self.onmessage=({data})=>{
  if(data.type==='pause'){clearInterval(timer);send('paused')}
  if(data.type==='resume')resume();
  if(data.type==='edit'){
    send('analysis',parse(data.value),{id:data.id});
    pendingQuery=data.query?{...data.query,id:data.id}:null;
  }
  if(data.type==='input'){
    lines=0;
    input=data.value.toString();
    self.columns=data.columns||64;
    pendingQuery=null;
    if(kind==='irb')send('source',input,parse(input));
  }
};
resume();
