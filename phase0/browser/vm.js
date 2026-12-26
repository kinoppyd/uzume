import create from './picoruby.js';

// A dedicated Ruby VM for each instance. No untrusted Ruby source is accepted.
const vm = await create({print: line => postMessage(line)});
if (vm._picorb_init() !== 0) throw Error('PicoRuby init failed');
console.log('Worker WASM linear memory bytes', vm.HEAPU8.byteLength);
function run(code) {
  if (vm.ccall('picorb_create_task','number',['string'],[code]) !== 0)
    throw Error('task creation failed');
}
run('@count = 0; puts "Ruby #{@count}"');
self.onmessage = ({data}) => {
  if (data === 'add') run('@count += 1; puts "Ruby #{@count}"');
  // Only triggered by the automated isolation test. Parent tears down this Worker.
  if (data === 'spin') run('puts "spinning"; while true; end; puts "unexpected exit"');
};
setInterval(() => {
  vm._mrb_tick_wasm();
  for (let i = 0; i < 12; i++) {
    if (vm._mrb_run_step_status() <= 0) break;
  }
}, 4);
