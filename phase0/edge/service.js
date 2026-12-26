import { DurableObject } from 'cloudflare:workers';
import make from './picoruby.js';
import wasm from './picoruby.wasm';

// The PoC sends only a number to fixed Ruby code. Never evaluate a comment.
async function increment(value) {
  const output = [];
  const vm = await make({
    instantiateWasm(imports, ready) {
      ready(new WebAssembly.Instance(wasm, imports));
    },
    print: line => output.push(line)
  });
  if (vm._picorb_init() !== 0) throw Error('PicoRuby init failed');
  // Keep the bridge synchronous and remove request-specific data immediately.
  globalThis.uzumeInput = value;
  try {
    const code = 'puts "count=#{JS.global[:uzumeInput].to_i + 1}"';
    vm.ccall('picorb_create_task', 'number', ['string'], [code]);
    for (let i = 0; i < 64 && !output.length; i++) {
      vm._mrb_tick_wasm();
      vm._mrb_run_step_status();
    }
  } finally {
    delete globalThis.uzumeInput;
  }
  const match = output.join('').match(/^count=(\d+)$/);
  if (!match) throw Error('PicoRuby output: ' + output.join(' '));
  return Number(match[1]);
}

export class Room extends DurableObject {
  async fetch(request) {
    if (request.headers.get('Upgrade') === 'websocket') {
      const [client, server] = Object.values(new WebSocketPair());
      this.ctx.acceptWebSocket(server);
      return new Response(null, { status:101, webSocket:client });
    }
    const sql = this.ctx.storage.sql;
    sql.exec('CREATE TABLE IF NOT EXISTS messages (id INTEGER PRIMARY KEY, body TEXT)');
    const body = await request.text();
    const id = sql.exec('INSERT INTO messages (body) VALUES (?) RETURNING id', body).one().id;
    for (const peer of this.ctx.getWebSockets()) peer.send(JSON.stringify({id,body}));
    return Response.json({id});
  }
}
export default {
  async fetch(request, env) {
    const room = env.ROOMS.getByName(new URL(request.url).pathname);
    const result = await room.fetch(request);
    if (result.webSocket) return result;
    const {id} = await result.json();
    return Response.json({id, ruby: await increment(id)});
  }
};
