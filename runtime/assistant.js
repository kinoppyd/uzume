// Lazy parser VM. This task only receives source text and local names, never
// the evaluated objects. It does not load IRB, Reline or execute the input.
import create from './parser.js';
async function read(name,json=false){
  const response=await fetch(new URL(name,import.meta.url));
  if(!response.ok)throw Error(name+' '+response.status);
  return json?response.json():response.text();
}
export async function setup(){
  const [vm,files,code]=await Promise.all([
    create({locateFile:()=>new URL('parser.wasm',import.meta.url).href,printErr:console.warn}),
    read('prism.json',true),read('highlighter.rb')
  ]);
  if(vm._picorb_init()!==0)throw Error('Prism VM init');
  for(const [name,text] of Object.entries(files)){
    vm.FS.mkdirTree('/'+name.slice(0,name.lastIndexOf('/')));
    vm.FS.writeFile('/'+name,text);
  }
  let answer;
  self.analysisResult=json=>answer=JSON.parse(json);
  if(vm.ccall('picorb_create_task','number',['string'],[code])!==0)throw Error('Prism init');
  function analyze(source,locals=[]){
    self.rubyAnalysis=JSON.stringify([source,locals]);
    answer=null;
    for(let i=0;i<80&&!answer;i++){
      vm._mrb_tick_wasm();
      vm._mrb_run_step_status();
    }
    if(!answer||answer.error)throw Error(answer?.error||'Prism解析失敗');
    return answer;
  }
  analyze('1 + 2');
  return analyze;
}
