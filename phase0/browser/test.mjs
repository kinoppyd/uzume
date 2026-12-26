import {createServer} from 'node:http';
import {readFileSync} from 'node:fs';
import {once} from 'node:events';
import {chromium} from 'playwright-core';
import assert from 'node:assert/strict';

const files = new Map();
for (const name of ['index.html','keys.rb','counter.js','vm.js','init.iife.js','picoruby.js','picoruby.wasm']) {
  const dir = name.startsWith('pico') || name.startsWith('init') ?
    'node_modules/@picoruby/wasm-wasi/dist/' : 'browser/';
  const type = {js:'text/javascript',html:'text/html',wasm:'application/wasm',rb:'text/plain'}[name.split('.').at(-1)];
  files.set('/'+name, [type,readFileSync(dir+name)]);
}
const server = createServer((req,res)=>{
  const asset = files.get(req.url);
  if (!asset) return res.writeHead(404).end();
  res.writeHead(200,{'Content-Type':asset[0]}).end(asset[1]);
});
let browser;
try {
  server.listen(0,'127.0.0.1');
  await once(server,'listening');
  browser = await chromium.launch({channel:'chrome',chromiumSandbox:true});
  console.log('Chrome',browser.version());
  const page = await browser.newPage();
  const errors = [];
  page.on('pageerror',e=>{console.error(e);errors.push(e.message)});
  page.on('console',m=>{if (!m.text().includes('404')) console.log(m.text().slice(0,200))});
  page.setDefaultTimeout(5000);
  const expectText = (selector,text)=>page.waitForFunction(([s,t])=>document.querySelector(s)?.textContent===t,[selector,text]);
  const count = (id,n)=>expectText('#'+id,'Ruby '+n);
  const start = Date.now();
  await page.goto('http://127.0.0.1:'+server.address().port+'/index.html');
  await expectText('#step','Step 1');
  console.log('DOM ready ms',Date.now()-start);
  await Promise.all([count('a',0),count('b',0)]);
  console.log('DOM + 2 Workers ready ms',Date.now()-start);
  assert.equal(page.workers().length,2);
  await page.click('#a button');
  await count('a',1);
  await count('b',0);
  await page.evaluate(()=>document.querySelector('#a').worker.postMessage('spin'));
  await expectText('#a','spinning');
  await page.keyboard.press('ArrowRight');
  await expectText('#step','Step 2');
  await page.click('#b button');
  await count('b',1);
  await expectText('#a','spinning');
  console.log('Ruby loop active, DOM and sibling responsive');
  for(let i=0;i<3;i++) {
    const closed = Promise.race(page.workers().map(w=>w.waitForEvent('close',{timeout:5000})));
    await page.evaluate(()=>{window.saved=document.querySelector('#a'); saved.remove()});
    await closed;
    assert.equal(page.workers().length,1);
    await page.evaluate(()=>document.body.append(saved));
    await count('a',0);
    assert.equal(page.workers().length,2);
    await page.click('#a button');
    await count('a',1);
    await count('b',1);
  }
  await page.keyboard.press('ArrowLeft');
  await expectText('#step','Step 1');
  assert.deepEqual(errors,[]);
  console.log('PASS DOM, isolation, component teardown and remount x3');
} finally {
  await browser?.close();
  server.close();
}
