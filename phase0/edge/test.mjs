import {Miniflare} from 'miniflare';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const dist = 'node_modules/@picoruby/wasm-wasi/dist/';
const mf = new Miniflare({
  host:'127.0.0.1', port:0, compatibilityDate:'2026-04-01',
  modules:[
    {type:'ESModule',path:'edge/service.js'},
    {type:'ESModule',path:'edge/picoruby.js',contents:readFileSync(dist+'picoruby.js','utf8')},
    {type:'CompiledWasm',path:'edge/picoruby.wasm',contents:readFileSync(dist+'picoruby.wasm')}
  ],
  durableObjects:{ROOMS:{className:'Room',useSQLite:true}}
});
let socket;
try {
  const upgrade = await mf.dispatchFetch('http://local/a',{headers:{Upgrade:'websocket'}});
  assert.equal(upgrade.status,101);
  socket = upgrade.webSocket;
  const events = [];
  socket.addEventListener('message', e => events.push(JSON.parse(e.data)));
  socket.accept();
  for (const [room,id] of [['a',1],['a',2],['b',1]]) {
    const res = await mf.dispatchFetch('http://local/'+room,{method:'POST',body:'テスト'+room});
    const body = await res.text();
    assert.equal(res.status,200,body.slice(0,400));
    assert.deepEqual(JSON.parse(body),{id,ruby:id+1});
    console.log(room,body);
  }
  for (let i=0; i<100 && events.length<2; i++) await new Promise(r=>setTimeout(r,10));
  assert.deepEqual(events,[{id:1,body:'テストa'},{id:2,body:'テストa'}]);
  console.log('PASS workerd, PicoRuby, Durable Objects, SQLite and WebSocket',events);
} finally {
  socket?.close();
  await mf.dispose();
}
