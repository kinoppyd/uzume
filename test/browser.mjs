import {chromium} from 'playwright-core';
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import {readFile, writeFile, mkdtemp, cp, mkdir, rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

const dir = await mkdtemp(join(tmpdir(),'uzume-'));
const deck = join(dir,'deck.md');
await cp('examples/demo',dir,{recursive:true});
const server = spawn(process.env.UZUME_EXE || 'bin/uzume',['preview',deck,'--port','0'],{stdio:['ignore','pipe','inherit']});
let browser;
try {
  const [line] = await once(server.stdout,'data',{signal:AbortSignal.timeout(20000)});
  const url = line.toString().match(/http:\/\/\S+/)[0];
  browser = await chromium.launch({channel:'chrome',chromiumSandbox:true});
  const page = await browser.newPage({reducedMotion:"reduce",viewport:{width:1000,height:600}});
  page.setDefaultTimeout(5000);
  const errors = [];
  page.on('pageerror',e=>{console.error(e); errors.push(e.message)});
  page.on('console',m=>console.log(m.text().slice(0,200)));
  await page.goto(url);
  const ready = ()=>page.waitForSelector('#stage[data-ready=true]');
  const route = r=>page.waitForFunction(key=>location.hash==='#'+key,r);
  const current = page.locator('article:visible');
  const key = async (name,r)=>{await page.keyboard.press(name);await route(r)};
  await ready();
  await route('start/cover');
  if (process.env.CAPTURE) await page.screenshot({path:'tmp/title.png'});
  const states = [];
  const routes = ['steps/first','steps/code','steps/double','steps/hide','steps/result','summary/end'];
  for (const r of routes) {
    await key('ArrowRight',r);
    states.push(await current.innerText());
    if (process.env.CAPTURE && r==='steps/double') await page.screenshot({path:'tmp/split.png'});
  }
  assert.match(states[1],/numbers =/);
  assert.match(states[2],/numbers.map/);
  assert.equal(states[3],states[0]);
  assert.doesNotMatch(states[4],/数値/);
  for (let i=4;i>=0;i--) {
    await key('ArrowLeft',routes[i]);
    assert.equal(await current.innerText(),states[i]);
  }
  await page.click('#next');
  await route('steps/code');
  await key('End','summary/end');
  await key('Home','start/cover');
  await key(' ','steps/first');
  await key('PageDown','steps/code');
  await key('PageUp','steps/first');
  await page.goto(url+'#steps/double');
  await route('steps/double');
  assert.equal(await current.innerText(),states[2]);
  console.log('PASS forward / back / buttons / hash');
  const source = await readFile(deck,'utf8');
  await writeFile(deck,source.replace('Rubyの配列','配列とmap'));
  await page.waitForSelector('article:visible h1:text("配列とmap")');
  await ready();
  await route('steps/double');
  await page.evaluate(()=>window.marker=123);
  await mkdir(join(dir,'styles'),{recursive:true});
  await writeFile(join(dir,'styles/local.css'),'#stage {color:rgb(17, 34, 51)}');
  await page.waitForFunction(()=>getComputedStyle(document.querySelector('#stage')).color==='rgb(17, 34, 51)');
  assert.equal(await page.evaluate(()=>window.marker),123);
  await writeFile(deck,source.replace('remove(example)','remove(nope)'));
  await page.waitForSelector('#diagnostic:visible');
  await route('steps/double');
  await writeFile(deck,source);
  await page.waitForSelector('article:visible h1:text("Rubyの配列")');
  await ready();
  assert.deepEqual(errors,[]);
  assert.equal((await page.request.get(url+'deck.md')).status(),404);
  console.log('PASS reload / CSS hot swap / diagnostic recovery / allowlist');
} finally {
  await browser?.close();
  server.kill();
  await rm(dir,{recursive:true,force:true});
}
