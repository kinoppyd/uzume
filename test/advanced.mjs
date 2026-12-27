import {chromium} from 'playwright-core';
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {once} from 'node:events';

const server=spawn('bin/uzume',['present','examples/advanced/deck.md','--port','0'],{stdio:['ignore','pipe','inherit']});
let browser;
try {
  const [line]=await once(server.stdout,'data',{signal:AbortSignal.timeout(8000)});
  const url=line.toString().match(/http:\/\/\S+/)[0];
  browser=await chromium.launch({channel:'chrome',chromiumSandbox:true});
  const page=await browser.newPage({viewport:{width:960,height:540}});
  page.setDefaultTimeout(4000);
  const errors=[];
  page.on('pageerror',e=>errors.push(e.message));
  page.on('console',m=>{if(['error','warning'].includes(m.type())) errors.push(m.text())});
  await page.goto(url);
  await page.waitForSelector('#stage[data-ready]');
  const key=k=>page.keyboard.press(k);
  const next=()=>key('ArrowRight');
  const prev=()=>key('ArrowLeft');
  const frame=page.locator('article:visible');
  const animations=()=>page.evaluate(()=>document.getAnimations().map(a=>a.effect.getTiming().delay));
  const capture=async (name,ms)=>{
    if(!process.env.CAPTURE) return;
    await page.evaluate(ms=>{for(const a of document.getAnimations()) a.currentTime=ms},ms);
    await page.screenshot({path:'tmp/advanced-'+name+'.png'});
  };
  await next();
  await key('.');
  await page.waitForSelector('#stage[data-paused]');
  assert.equal(await frame.locator('strong').count(),2);
  assert.equal(await frame.locator('strong [data-unit=char]').count(),8);
  const delays=await animations();
  assert.deepEqual(delays.slice(-3),[1500,1980,2460]);
  await capture('list',2120);
  await key('.');
  assert.ok(await page.evaluate(()=>document.getAnimations().every(a=>a.playState==='running')));
  await next();
  assert.equal(await frame.getAttribute('data-route'),'story/idea');
  assert.equal(await frame.locator('[data-unit]').count(),0);
  assert.deepEqual(await frame.locator('strong').allTextContents(),['前後の空白','大文字']);
  await prev();
  await key('.');
  assert.deepEqual((await animations()).slice(-3),[960,480,0]);
  await next();
  assert.equal(await frame.getAttribute('data-route'),'cover/title');
  await next();
  await next();
  await next();
  await key('.');
  assert.equal(await frame.locator('code [data-unit=line]').count(),3);
  assert.ok(await frame.locator('[data-unit=word]').count()>3);
  await capture('lines',1100);
  await next();
  assert.equal(await frame.locator('code span').count(),0);
  for(const [name,expression] of [['ruby','name.strip'],['js','name.trim()']]) {
    if(name==='js') await page.goto(url+'#js/before');
    await page.waitForURL('**/#'+name+'/before');
    await page.evaluate(()=>window.fitReady);
    const original=await frame.locator('pre').textContent();
    await next();
    await key('.');
    const node=frame.locator('span[data-ast]').filter({hasText:expression});
    assert.equal(await node.textContent(),expression);
    assert.equal(await node.evaluate(el=>el.getAnimations().length),1);
    assert.ok(await node.locator('i[style*="--light"]').count(),name+' retains highlighted tokens');
    assert.equal(await frame.locator('samp').count(),name==='ruby'?2:4);
    if(name==='js') {
      const gap=await frame.locator('pre').evaluate(pre=>{
        for (const a of document.getAnimations()) a.currentTime=550;
        const [left,right]=[...pre.querySelectorAll('[data-ast]')].slice(1).map(n=>n.getBoundingClientRect());
        return right.left-left.right;
      });
      assert.ok(gap>0,'reordered JS expressions should clear each other');
    }
    await capture(name,520);
    await prev();
    assert.equal(await node.textContent(),expression);
    assert.ok(await node.locator('i[style*="--dark"]').count(),name+' retains tokens in reverse');
    await next();
    assert.equal(await frame.locator('pre').textContent(),original);
    assert.equal(await page.locator('[data-ast]').count(),0);
    assert.equal(await frame.locator('pre code span').count(),0);
  }
  await page.goto(url+'#js/after');
  await page.waitForURL('**/#js/after');
  await next();
  await key('.');
  const op=await frame.locator('.block').evaluate(el=>{
    const animations=el.getAnimations();
    for(const a of animations) a.currentTime=250;
    return [animations.length,parseFloat(getComputedStyle(el).opacity)];
  });
  assert.equal(op[0],2);
  assert.ok(op[1]>0 && op[1]<1);
  await next();
  assert.deepEqual(errors,[]);
  console.log('PASS formatted stagger, pause, reverse, skip, CSS cues and Ruby/JS morph');
} finally {
  server.kill();
  await browser?.close();
}
