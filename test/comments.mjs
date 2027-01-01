import {local} from '../live/local.mjs';
import {chromium} from 'playwright-core';
import {execFile,spawn} from 'node:child_process';
import {promisify} from 'node:util';
import {once} from 'node:events';
import assert from 'node:assert/strict';
import {mkdtemp,readFile,writeFile,rm} from 'node:fs/promises';
import {join,resolve} from 'node:path';
import {tmpdir} from 'node:os';
import jsQR from 'jsqr';
import sharp from 'sharp';

async function verifyQR(bytes,url){
  const {data,info}=await sharp(bytes).ensureAlpha().raw().toBuffer({resolveWithObject:true});
  assert.equal(jsQR(data,info.width,info.height)?.data,url);
}
const dir=await mkdtemp(join(tmpdir(),'uzume-room-'));
const key=crypto.randomUUID();
const mf=local(key);
const exe=resolve(process.env.UZUME_EXE || 'bin/uzume'), deck=resolve('examples/motion/deck.md');
let browser,server;
try {
  const base=(await mf.ready).origin;
  const opts={cwd:dir,env:{...process.env,UZUME_ADMIN_KEY:key,UZUME_LIVE_URL:base}};
  const cli=async (...args)=>(await promisify(execFile)(exe,args,opts)).stdout;
  await writeFile(join(dir,'config.json'),JSON.stringify({interval:1000,blocked:['NG'],limit:40,visible:2}));
  const start=await cli('live','start','--config','config.json');
  const room=start.match(/http:\/\/\S+/)[0];
  const id=room.split('/').pop();
  assert.match(start,/[▀▄█]/);
  await verifyQR(await readFile(join(dir,'recordings',id+'.png')),room);
  for(const n of [0,120,340,1024]){
    const url='https://example.org/rooms/'+id+'?text='+'a'.repeat(n);
    const native=!!process.env.UZUME_EXE;
    const program=native?exe:'ruby';
    const args=native?['--internal-qr']:['-r./lib/uzume/qr','-e','STDOUT.binmode.write(Uzume::QR.new(STDIN.read).png)'];
    const child=spawn(program,args,{stdio:['pipe','pipe','inherit']});
    const chunks=[];
    child.stdout.on('data',chunk=>chunks.push(chunk));
    child.stdin.end(url);
    assert.equal((await once(child,'close'))[0],0);
    const output=Buffer.concat(chunks);
    await verifyQR(native?output.subarray(output.indexOf(0)+1):output,url);
  }
  for (const path of ['/auth','/export','/socket']) assert.equal((await fetch(room+path)).status,403);
  assert.equal((await fetch(base+'/index.html')).status,404);
  const post=async message=>(await fetch(room+'/messages',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({message})})).status;
  assert.equal(await post('early'),409);
  server=spawn(exe,['present',deck,'--live','--port','0'],{...opts,env:{...opts.env,UZUME_REQUIRE_AOT:'1'},stdio:['ignore','pipe','inherit']});
  const [line]=await once(server.stdout,'data',{signal:AbortSignal.timeout(30000)});
  const url=line.toString().match(/http:\/\/\S+/)[0];
  assert.equal((await fetch(url+'_live')).status,404);
  browser=await chromium.launch({channel:'chrome',chromiumSandbox:true});
  const page=await browser.newPage({reducedMotion:'reduce'});
  const phone=await browser.newPage({viewport:{width:390,height:780}});
  const errors=[];
  for(const p of [page,phone]){
    p.setDefaultTimeout(6000);
    p.on('pageerror',e=>errors.push(e.message));
    p.on('console',m=>{if(m.type()==='error' && !m.text().includes('503'))console.error(m.text().slice(0,140))});
  }
  await page.addInitScript(()=>{
    const Socket=window.WebSocket;
    window.WebSocket=class extends Socket {
      constructor(...args){super(...args); window.presenterSocket=this}
    };
  });
  await page.route('**/_live',route=>route.fulfill({status:503,body:'{}'}));
  await page.goto(url+'#loop/first');
  await page.waitForSelector('#stage[data-ready]');
  const lost=()=>page.waitForFunction(()=>document.querySelector('#comment-status').textContent==='再接続中');
  await lost();
  await page.keyboard.press('ArrowRight');
  await page.waitForURL('**/#loop/braces');
  await page.keyboard.press('ArrowLeft');
  await page.unroute('**/_live');
  const ready=()=>page.waitForFunction(()=>document.querySelector('#comment-status').textContent==='接続済み');
  await ready();
  await phone.goto(room);
  assert.equal(await phone.locator('article').count(),0);
  assert.equal(await post('nＧ'),422);
  assert.equal(await post('あ'.repeat(41)),422);
  await page.emulateMedia({reducedMotion:'no-preference'});
  const msg='<img src=x onerror=alert(1)>';
  await phone.fill('textarea',msg);
  await phone.click('button');
  await page.waitForSelector('#messages p');
  assert.equal(await page.locator('#messages').textContent(),msg);
  assert.equal(await page.locator('#messages img').count(),0);
  assert.equal(await post('spam'),429);
  console.log('PASS anonymous form, privilege separation, rate limit, NG, plain text');
  assert.equal(await page.locator('#comment-mode').count(),0);
  assert.equal(await page.getAttribute('#comments','data-mode'),'overlay');
  const travel=await page.locator('#messages p').evaluate(el=>{
    const animation=el.getAnimations()[0];
    animation.pause();
    const {duration,delay}=animation.effect.getTiming();
    const slide=document.querySelector('#stage').getBoundingClientRect();
    const positions=[0,.5,1].map(fraction=>{
      // timeScroll compensates for layout time with a negative CSS delay.
      animation.currentTime=delay+duration*fraction;
      const box=el.getBoundingClientRect();
      return [box.left,box.right,getComputedStyle(el).visibility];
    });
    return {positions,left:slide.left,right:slide.right,duration};
  });
  const [enter,middle,exit]=travel.positions;
  assert.ok(travel.duration>4700 && travel.duration<5300);
  assert.ok(Math.abs(enter[0]-travel.right)<1 && Math.abs(exit[1]-travel.left)<1);
  assert.ok(enter[0]>middle[0] && middle[0]>exit[0]);
  assert.equal(middle[2],'visible');
  assert.equal(exit[2],'hidden');
  // Deliver a burst without waiting for the anonymous form's posting interval.
  await page.evaluate(()=>{
    for(const message of ['短い投稿','長い投稿です。\n次の行も同じ列に流します']){
      const data=JSON.stringify({message,slide_id:'loop',step_id:'first'});
      window.presenterSocket.dispatchEvent(new MessageEvent('message',{data}));
    }
  });
  const rowsOnScreen=page.locator('#messages p');
  assert.equal(await rowsOnScreen.count(),2);
  assert.equal(await rowsOnScreen.first().textContent(),'短い投稿');
  const boxes=await rowsOnScreen.evaluateAll(nodes=>nodes.map(n=>n.getBoundingClientRect().toJSON()).sort((a,b)=>a.y-b.y));
  assert.ok(boxes[0].bottom<=boxes[1].top);
  const [short,long]=await rowsOnScreen.evaluateAll(nodes=>nodes.map(el=>{
    const duration=el.getAnimations()[0].effect.getTiming().duration;
    const distance=el.parentElement.clientWidth+el.getBoundingClientRect().width;
    return {duration,speed:distance/duration};
  }));
  assert.ok(short.duration>=4500 && short.duration<long.duration && long.duration<=6000);
  assert.ok(short.speed<long.speed);
  await page.emulateMedia({reducedMotion:'reduce'});
  assert.equal(await rowsOnScreen.first().evaluate(el=>el.getAnimations()[0].animationName),'comment-scroll');
  console.log('PASS fixed live right-to-left travel without selector, width-based speed and row limit');
  await page.keyboard.press('ArrowRight');
  await page.waitForURL('**/#loop/braces');
  assert.equal(await page.locator('#messages p').count(),0);
  await page.evaluate(()=>window.presenterSocket.close(4001));
  await lost();
  await page.context().setOffline(true);
  await page.keyboard.press('ArrowRight');
  await page.waitForURL('**/#loop/result');
  await page.context().setOffline(false);

  await ready();
  await new Promise(r=>setTimeout(r,1100));
  assert.equal(await post('after reconnect'),200);
  await page.waitForSelector('#messages p');
  const initial=(await cli('live','export')).trim();
  const file=(await cli('live','close')).trim();
  assert.notEqual(initial,file);
  assert.equal(await post('late'),410);
  const rows=JSON.parse(await readFile(join(dir,file),'utf8'));
  assert.equal(rows.length,2);
  assert.deepEqual(rows.map(r=>r.step_id),['first','result']);
  assert.deepEqual(Object.keys(rows[0]).sort(),['message','offset_ms','slide_id','step_id']);
  assert.ok(rows[1].offset_ms>=1000);
  console.log('PASS progress, reconnect, JSON, close');
  rows[0].offset_ms=800;
  await writeFile(join(dir,file),JSON.stringify(rows.slice(0,1)));
  await cli('build',deck,'--target','web','--comments',file);
  await page.route('**/*',route=>{
    const u=new URL(route.request().url());
    assert.equal(u.origin,new URL(url).origin);
    return route.fulfill({path:join(dir,'dist',u.pathname==='/'?'index.html':u.pathname)});
  });
  await page.goto(url+'?web#loop/first');
  await page.waitForSelector('#comments[data-mode=side]');
  assert.equal(await page.inputValue('#comment-mode'),'side');
  assert.equal(await page.locator('#messages p').count(),0);
  await page.waitForSelector('#messages p');
  assert.equal(await page.locator('#messages').textContent(),msg);
  await page.selectOption('#comment-mode','off');
  assert.ok(await page.isHidden('#comments'));
  await page.selectOption('#comment-mode','overlay');
  await page.emulateMedia({reducedMotion:'no-preference'});
  assert.equal(await page.locator('#messages p').evaluate(el=>el.getAnimations().length),0);
  await page.emulateMedia({reducedMotion:'reduce'});
  await page.keyboard.press('ArrowRight');
  assert.equal(await page.locator('#messages p').count(),0);
  await page.keyboard.press('ArrowLeft');
  await page.waitForSelector('#messages p');
  assert.deepEqual(errors,[]);
  console.log('PASS reviewed static replay, display modes, step restart');
} finally {
  server?.kill();
  await browser?.close();
  await mf.dispose();
  await rm(dir,{recursive:true,force:true});
}
