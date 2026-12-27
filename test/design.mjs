import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import {chromium} from 'playwright-core';

const server=spawn(process.env.UZUME_EXE||'bin/uzume',['present','examples/design/deck.md','--port','0'],{stdio:['ignore','pipe','inherit']});
let browser;
try{
  const [line]=await once(server.stdout,'data',{signal:AbortSignal.timeout(20000)});
  const url=line.toString().match(/http:\/\/\S+/)[0];
  browser=await chromium.launch({channel:'chrome',chromiumSandbox:true,
    args:['--use-fake-device-for-media-stream','--use-fake-ui-for-media-stream']});
  const p=await browser.newPage({reducedMotion:'reduce',viewport:{width:1280,height:720}});
  const errors=[],assets=[];
  p.on('pageerror',e=>errors.push(e.message));
  p.on('request',r=>assets.push(r.url().slice(url.length)));
  p.on('console',msg=>{if(msg.type()==='warning'&&!msg.text().includes('prism.json 404'))console.log(msg.text().slice(0,200))});
  const key=k=>p.keyboard.press(k);
  const active=p.locator('uz-irb:visible');
  const input=active.locator('textarea');
  const ready=()=>active.locator('small:text("待機中")').waitFor();
  const value=text=>p.waitForFunction(t=>document.activeElement.value===t,text);
  const submit=async(code,result)=>{
    await input.fill(code);
    await key('Enter');
    await active.locator('.result').filter({hasText:result}).last().waitFor();
  };
  const capture=async name=>{if(process.env.CAPTURE)await p.screenshot({path:'tmp/verify/'+name+'.png'})};
  p.setDefaultTimeout(6000);
  await p.goto(url);
  await p.waitForSelector('#stage[data-ready]');
  await p.evaluate(()=>window.fitReady);
  assert.equal(assets.includes('parser.wasm'),false);
  assert.equal(await p.locator('article:visible samp.marked').getAttribute('data-n'),'2');
  assert.equal(await p.locator('article:visible pre').getAttribute('data-label'),'app/models/pattern.rb');
  await capture('source');
  const meter=p.locator('footer .meter uz-spectrogram');
  await meter.locator('small:text("停止中")').waitFor({state:'attached'});
  assert.equal(await meter.locator('button').isVisible(),false);
  for(const viewport of [{width:1280,height:720},{width:1440,height:720},{width:1024,height:768}]){
    await p.setViewportSize(viewport);
    await p.waitForFunction(()=>{
      const box=document.querySelector('#stage').getBoundingClientRect();
      return Math.abs(box.left+box.right-innerWidth)<1 && Math.abs(box.top+box.bottom-innerHeight)<1;
    });
    const stage=await p.locator('#stage').boundingBox();
    const plot=await meter.locator('canvas').boundingBox();
    assert.ok(Math.abs(plot.x-stage.x)<0.5 && Math.abs(plot.width-stage.width)<0.5);
    assert.ok(Math.abs(plot.y+plot.height-stage.y-stage.height)<0.5);
    const nav=await p.locator('footer nav').boundingBox();
    assert.ok(nav.y+nav.height<=plot.y);
    assert.equal((await p.locator('#progress').boundingBox()).y,0);
  }
  await p.setViewportSize({width:1280,height:720});
  for(const mode of ['led','normal']){
    const edges=await meter.evaluate((el,mode)=>{
      el.style.setProperty('--spectrum-mode',mode);
      el.draw(Array(32).fill(180));
      const {width,height}=el.canvas;
      const bottom=el.ctx.getImageData(0,height-1,width,1).data;
      el.style.removeProperty('--spectrum-mode');
      return [bottom[3],bottom.at(-1)];
    },mode);
    assert.deepEqual(edges,[255,255]);
  }
  const hitBar=async()=>{
    const rect=await meter.locator('canvas').boundingBox();
    await p.mouse.click(rect.x+rect.width/2,rect.y+rect.height/2);
  };
  await hitBar();
  assert.equal(await meter.evaluate(el=>!!el.audio),false);
  await key('m');
  await p.locator('#mic-notice:text("マイクを開始しました")').waitFor();
  assert.equal(await p.locator('#mic-controls').isVisible(),false);
  await hitBar();
  assert.equal(await meter.evaluate(el=>el.stream.active),true);
  await key('m');
  await p.locator('#mic-notice:text("マイクを停止しました")').waitFor();
  assert.equal(await meter.evaluate(el=>!!el.stream),false);
  await p.locator('#mic-notice').waitFor({state:'hidden'});
  await key('m');
  await p.locator('footer uz-spectrogram[data-active]').waitFor({state:'attached'});
  await key('Shift+m');
  assert.equal(await meter.evaluate(el=>!!el.stream),false);
  assert.equal(await p.textContent('#mic-notice'),'マイクをすべて停止しました');
  // A permission grant arriving after stop-all must release the track without starting input.
  await p.evaluate(()=>{
    navigator.mediaDevices.getUserMedia=()=>new Promise(resolve=>{
      window.grant=()=>resolve({getTracks:()=>[{stop(){window.released=true}}]});
    });
  });
  await key('m');
  await p.waitForFunction(()=>!!window.grant);
  await key('Shift+m');
  await p.evaluate(()=>window.grant());
  await p.waitForFunction(()=>window.released);
  assert.equal(await meter.evaluate(el=>!!el.audio),false);
  await p.evaluate(()=>{
    navigator.mediaDevices.getUserMedia=async()=>{throw new DOMException('Denied','NotAllowedError')};
  });
  await key('m');
  await p.locator('#mic-notice:text("マイクの許可が必要です")').waitFor();
  await key('i');
  await ready();
  assert.ok(assets.includes('parser.wasm'));
  assert.ok(!assets.includes('irb-gems.json'));
  await active.locator('.examples button').click();
  await active.locator('.mirror .tok-keyword').first().waitFor();
  assert.equal(await active.locator('.command').count(),0);
  await key('Enter');
  await active.locator('.result:text("8, 16, 24")').waitFor();
  await input.fill('"hello".up');
  await active.locator('.signature:text("String#upcase")').waitFor();
  await key('ArrowDown');
  await key('Enter');
  await value('"hello".upcase');
  assert.equal(await active.locator('.command').count(),1);
  await key('Enter');
  await active.locator('.result').filter({hasText:"HELLO"}).waitFor();
  await input.fill('def greet(name)');
  await key('Enter');
  await value('def greet(name)\n  ');
  await p.keyboard.insertText('"こんにちは、#{name}"');
  await key('Enter');
  await p.keyboard.insertText('end');
  await value('def greet(name)\n  "こんにちは、#{name}"\nend');
  await key('Enter');
  await ready();
  await submit('greet("Ruby")','こんにちは、Ruby');
  await input.fill('gre');
  await active.locator('.signature:text("greet")').waitFor();
  assert.match(await active.locator('.signature').textContent(),/name/);
  await key('Escape');
  await input.fill('');
  await submit('foo = 123','123');
  await input.fill('foo');
  await p.waitForFunction(()=>document.querySelector('#panel .mirror').textContent.startsWith('foo'));
  await key('Enter');
  await active.locator('.command:text-is("foo")').waitFor();
  await ready();
  assert.equal(await active.locator('.command').last().locator('.tok-call').count(),0);
  await submit('(1..100).to_a',/100\s*\]/);
  assert.ok((await active.locator('.result').last().textContent()).includes('\n'));
  await capture('results');
  await active.locator('.clear').click();
  assert.equal(await active.locator('.log').textContent(),'');
  await submit('foo + 1','124');
  await key('Escape');
  await key('ArrowRight');
  const zoom=p.locator('#image-zoom');
  await capture('gallery');
  await p.locator('article:visible img').nth(1).click();
  assert.equal(await zoom.getAttribute('data-mode'),'manual');
  await key('Escape');
  assert.equal(await zoom.isVisible(),false);
  for(const alt of ['ストライプ','同心円','階段']){
    await key('ArrowRight');
    assert.equal(await zoom.getAttribute('data-mode'),'step');
    assert.equal(await zoom.locator('img').getAttribute('alt'),alt);
  }
  await key('ArrowRight');
  assert.equal(await zoom.isVisible(),false);
  await key('ArrowRight');
  assert.equal(await p.locator('#stage').getAttribute('data-scheme'),'dark');
  await capture('erb');
  await key('ArrowRight');
  await ready();
  await input.focus();
  await key('ArrowUp');
  assert.equal(await input.inputValue(),'foo + 1');
  assert.equal(await active.locator('.result').count(),0);
  await key('Enter');
  await active.locator('.exception').waitFor();
  assert.equal(await active.locator('.warning').isVisible(),false);
  await p.route('**/prism.json',r=>r.fulfill({status:404,body:'missing'}));
  await p.route('**/signatures.json',r=>r.fulfill({status:404,body:'missing'}));
  await p.reload();
  await ready();
  await active.locator('.warning').waitFor();
  await input.focus();
  await key('ArrowUp');
  assert.equal(await input.inputValue(),'');
  await submit('3 * 7','21');
  assert.deepEqual(errors,[]);
  console.log('PASS code, image zoom, IRB highlighting, completion, indentation, history, fallback');
}catch(e){
  if(browser){
    const page=browser.contexts()[0].pages()[0];
    console.error((await page.locator('body').innerText()).slice(-680),await page.locator('textarea').first().inputValue({timeout:300}).catch(()=>null));
  }
  throw e;
}finally{
  server.kill();
  await browser?.close();
}
