import {DurableObject} from 'cloudflare:workers';
import {form} from './form.mjs';

const json=(value,status=200)=>Response.json(value,{status,headers:{'Cache-Control':'no-store'}});
const error=(status,message)=>json({error:message},status);
const missing=()=>error(404,'ルームが見つかりません。');
const expired=()=>error(410,'受付は終了しました。');
const validId=value=>typeof value==='string' && /^[a-zA-Z0-9_-]+$/.test(value);
const normalize=s=>s.normalize('NFKC').toLowerCase();
const bounded=(v,max)=>Number.isInteger(v) && v>0 && v<=max;

export default {
  async fetch(request,env) {
    const {pathname}=new URL(request.url);
    const create=pathname==='/rooms' && request.method==='POST';
    const match=pathname.match(/^\/rooms\/([a-f0-9]{32})(?:\/(messages|socket|auth|export|close))?$/);
    if (!create && !match) return missing();
    const action=create?'create':match[2]||'form';
    if (['create','auth','export','close'].includes(action) &&
        (!env.ADMIN_KEY || request.headers.get('Authorization')!=='Bearer '+env.ADMIN_KEY))
      return error(403,'権限がありません。');
    const post=['create','messages','close'].includes(action);
    if (request.method!==(post?'POST':'GET')) return missing();
    if (post && (request.headers.get('Content-Type')!=='application/json' ||
        !bounded(Number(request.headers.get('Content-Length')),16384))) return error(400,'投稿形式を確認してください。');
    const id=create?crypto.randomUUID().replaceAll('-',''):match[1];
    const url=new URL(request.url);
    url.pathname='/'+id+'/'+action;
    return env.ROOMS.getByName(id).fetch(new Request(url,request));
  }
};

export class Room extends DurableObject {
  recent=new Map();
  get sql(){return this.ctx.storage.sql}
  get state(){return this.ctx.storage.kv.get('state')}
  save(state){this.ctx.storage.kv.put('state',state)}
  async alarm(){
    for (const peer of this.ctx.getWebSockets()) peer.close(1000,'expired');
    await this.ctx.storage.deleteAll();
  }
  async fetch(request){
    const [,id,action]=new URL(request.url).pathname.split('/');
    const data=request.method==='POST'?await request.json().catch(()=>null):null;
    const state=this.state;
    if (action==='create'){
      if(state) return error(409,'作成済みです。');
      const {limit=120,interval=2500,blocked=[],visible=5}=data||{};
      if(!data || !bounded(limit,500)||!bounded(interval,60000)||!bounded(visible,12)||
          !Array.isArray(blocked)||blocked.some(w=>typeof w!=='string'||!w.trim()))
        return error(400,'制限の設定が不正です。');
      const expires=Date.now()+7*86400000;
      this.sql.exec('CREATE TABLE comments (id INTEGER PRIMARY KEY, slide_id TEXT, step_id TEXT, offset_ms INTEGER, message TEXT)');
      this.save({limit,interval,visible,blocked:blocked.map(normalize),token:crypto.randomUUID(),expires});
      await this.ctx.storage.setAlarm(expires);
      return json({id});
    }
    if(!state || Date.now()>=state.expires) return missing();
    if(action==='export') return json(this.sql.exec('SELECT slide_id, step_id, offset_ms, message FROM comments ORDER BY id').toArray());
    if(action==='close'){
      this.save({...state,closed:true});
      for (const peer of this.ctx.getWebSockets()) peer.close(1000,'closed');
      return json({closed:true});
    }
    if(state.closed) return expired();
    if(action==='auth') return json({token:state.token,visible:state.visible});
    if(action==='form') return form(state.limit);
    if(action==='socket'){
      if(request.headers.get('Upgrade')?.toLowerCase()!=='websocket' ||
         request.headers.get('Sec-WebSocket-Protocol')?.split(/,\s*/)[1]!==state.token)
        return error(403,'接続できません。');
      const [client,server]=Object.values(new WebSocketPair());
      for(const peer of this.ctx.getWebSockets()) peer.close(1000,'replaced');
      this.ctx.acceptWebSocket(server);
      return new Response(null,{status:101,webSocket:client,headers:{'Sec-WebSocket-Protocol':'uzume'}});
    }
    if(action!=='messages') return missing();
    if(!state.slide_id) return error(409,'発表開始までお待ちください。');
    const message=typeof data?.message==='string'?data.message.trim():'';
    if(!message || Array.from(message).length>state.limit || state.blocked.some(w=>normalize(message).includes(w)))
      return error(422,'文字数または内容を確認してください。');
    const now=Date.now();
    // Never write client addresses to SQLite or include them in the recording.
    const source=request.headers.get('CF-Connecting-IP')||'local';
    for(const [key,time] of this.recent) if(now-time>=state.interval) this.recent.delete(key);
    if(this.recent.has(source)) return error(429,'少し待ってから送信してください。');
    this.recent.set(source,now);
    const {slide_id,step_id}=state;
    const offset_ms=Math.max(0,now-state.start);
    this.sql.exec('INSERT INTO comments(slide_id,step_id,offset_ms,message) VALUES (?,?,?,?)',slide_id,step_id,offset_ms,message);
    for(const peer of this.ctx.getWebSockets()){
      try{peer.send(JSON.stringify({slide_id,step_id,offset_ms,message}))}catch{/* retained for export */}
    }
    return json({ok:true});
  }
  webSocketClose(peer,code,reason){
    peer.close(code===1000?1000:4000,reason);
  }
  webSocketMessage(peer,raw){
    const state=this.state;
    if(!state || state.closed || typeof raw!=='string' || raw.length>4096) return;
    if(raw==='ping') return peer.send('pong');
    let data;
    try{data=JSON.parse(raw)}catch{return}
    if(!validId(data?.slide_id)||!validId(data.step_id)||!validId(data.visit)) return;
    if(state.visit!==data.visit){
      this.save({...state,slide_id:data.slide_id,step_id:data.step_id,visit:data.visit,start:Date.now()});
    }
    peer.send('ready');
  }
}
