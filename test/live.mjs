import {chromium} from 'playwright-core';
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import {mkdtemp,readFile,writeFile,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

const dir = await mkdtemp(join(tmpdir(),'uzume-live-'));
const deck = join(dir,'deck.md');
const source = await readFile('examples/live/deck.md','utf8');
await writeFile(deck,source);
const server = spawn(process.env.UZUME_EXE || 'bin/uzume',['preview',deck,'--port','0'],{stdio:['ignore','pipe','inherit']});
let browser;
try {
  const [line] = await once(server.stdout,'data',{signal:AbortSignal.timeout(20000)});
  const url = line.toString().match(/http:\/\/\S+/)[0];
  browser = await chromium.launch({channel:'chrome',chromiumSandbox:true,
    args:['--use-fake-device-for-media-stream','--use-fake-ui-for-media-stream']});
  const page = await browser.newPage({reducedMotion:"reduce",viewport:{width:1100,height:660}});
  page.setDefaultTimeout(6000);
  const errors = [];
  page.on('pageerror',e=>{console.error(e); errors.push(e.message)});
  page.on('console',m=>console.log(m.text().slice(0,220)));
  const key = k => page.keyboard.press(k);
  const at = route=>page.waitForFunction(r=>location.hash==='#'+r,route);
  const active = page.locator("article:not([inert]) uz-irb:visible, #overlay uz-irb:visible");
  const editor = active.locator('textarea');
  const ready = async()=>active.locator('small:text("待機中")').waitFor();
  async function evaluate(code,output){
    await editor.fill(code);
    await key('Enter');
    await active.locator('.log div').filter({hasText:output}).last().waitFor();
    await ready();
  }
  await page.goto(url);
  await page.waitForSelector('#stage[data-ready=true]');
  assert.equal(page.workers().length,0);
  const boot=Promise.withResolvers();
  await page.route('**/irb.rb',async route=>{
    await boot.promise;
    await route.continue();
  },{times:1});
  await key('i');
  assert.equal(await active.getAttribute('data-state'),'boot');
  await page.keyboard.type('12 + 3');
  await key('Enter');
  assert.equal(await editor.inputValue(),'12 + 3');
  boot.resolve();
  await ready();
  await active.locator('.result').filter({hasText:'⇒ 15'}).waitFor();
  assert.equal(await active.getAttribute('data-input'),'terminal');
  assert.equal(await active.locator('.run').isVisible(),false);
  assert.ok(await editor.evaluate(el=>el===document.activeElement));
  await evaluate('a = 21','⇒ 21');
  await evaluate('a * 2','⇒ 42');
  await editor.fill('a +');
  await key('Enter');
  await page.waitForFunction(()=>document.activeElement.value.includes('\n'));
  await key('Control+Enter');
  await active.locator('.exception').filter({hasText:'SyntaxError'}).waitFor();
  await ready();
  await evaluate('puts "Uzume"; a+2','⇒ 23');
  assert.match(await active.innerText(),/Uzume/);
  await key('Space'); await key('ArrowRight'); await key('PageDown');
  await at('start/cover');
  await key('Escape');
  await key('ArrowRight');
  await at('console/first');
  await ready();
  await active.locator('.screen').click();
  await page.keyboard.type('6 * 7');
  await key('Enter');
  await active.locator('.result').filter({hasText:'⇒ 42'}).waitFor();
  assert.ok(await active.evaluate(el=>{
    const result=el.querySelector('.result').getBoundingClientRect();
    const prompt=el.querySelector('.prompt').getBoundingClientRect();
    return prompt.top>=result.bottom-1 && prompt.top-result.bottom<result.height;
  }));
  await evaluate('a',/(NoMethod|Name)Error/);
  await active.locator('.clear').click();
  assert.equal(await active.locator('.log').textContent(),'');
  await evaluate('a = [1, 2, 3]','⇒ [1, 2, 3]');
  await evaluate('a.map { |n| n * 2 }','⇒ [2, 4, 6]');
  if(process.env.CAPTURE) await page.screenshot({path:'tmp/live-irb.png'});
  await evaluate('(1..200).to_a',/200\s*\]/);
  const screen=active.locator('.screen');
  assert.ok(await screen.evaluate(el=>el.scrollTop>0 && el.scrollHeight-el.scrollTop-el.clientHeight<4));
  await screen.evaluate(el=>el.scrollTop=0);
  await page.waitForFunction(()=>!document.querySelector('uz-irb').follow);
  await page.keyboard.type('a.si');
  await active.locator('.completion [role=option]').filter({hasText:'size'}).first().waitFor();
  assert.ok(await screen.evaluate(el=>el.scrollHeight-el.scrollTop-el.clientHeight<4));
  await key('Escape');
  await editor.fill('');
  await key('Escape');
  await key('ArrowRight');
  await at('console/next');
  await evaluate('a.size','⇒ 3');
  await key('Escape');
  await key('i');
  await ready();
  await evaluate('a+5','⇒ 26');
  assert.equal(page.workers().length,2);
  console.log('PASS binding, errors, global / inline isolation, focus and step continuity');

  await editor.fill('puts "開始"; while true; end');
  await key('Enter');
  await active.locator('.print:text("開始")').waitFor();
  await key('Escape');
  await key('ArrowRight');
  await at('sound/listen');
  const mic = page.locator('uz-spectrogram:visible');
  await mic.locator('small:text("停止中")').waitFor();
  assert.equal(await mic.evaluate(el=>!!el.stream),false);
  await mic.locator('button').click();
  await mic.locator('small:text("入力中")').waitFor();
  await page.waitForFunction(()=>{
    const c = document.querySelector('canvas');
    const image = c.getContext('2d').getImageData(0,0,c.width,c.height);
    return image.data.some((v,i)=>i%4===0 && v>120);
  });
  await page.waitForFunction(()=>document.querySelector('uz-spectrogram').bars.some(v=>v>0));
  assert.equal(await mic.evaluate(el=>el.bars.length),32);
  console.log('FFT', await mic.locator('small').innerText());
  await mic.evaluate(el=>window.testTrack=el.stream.getTracks()[0]);
  if(process.env.CAPTURE) {
    await page.waitForTimeout(2400);
    await page.screenshot({path:'tmp/live-mic.png'});
  }
  await key('Escape'); await key('ArrowRight');
  await at('end/finish');
  assert.equal(await page.evaluate(()=>testTrack.readyState),'ended');
  assert.equal(await page.locator('#stop-mics').isVisible(),false);
  await key('ArrowLeft'); await at('sound/listen');
  await mic.locator('small:text("停止中")').waitFor();
  await page.evaluate(()=>{
    navigator.mediaDevices.getUserMedia = async()=>{throw new DOMException('Denied','NotAllowedError')};
  });
  await mic.locator('button').click();
  await mic.locator('small:text("許可")').waitFor();
  assert.equal(await mic.evaluate(el=>el.audio),null);
  await key('Escape');
  await key('ArrowLeft'); await at('console/next');
  await ready();
  await evaluate('a[1] * 3','⇒ 6');
  console.log('PASS microphone FFT, teardown, suspend and resume');
  await key('Escape'); await key('i');
  await active.locator('.reset').click();
  await ready();
  await evaluate('7 * 8','⇒ 56');
  console.log('PASS runaway control and restart');
  await key('Escape');
  await writeFile(deck,source.replace('id: mic','id: mic\nlifecycle: persistent')
    .replace('globals:', 'globals:\n  - component: spectrogram\n    trigger: v\n    display: footer'));
  await page.waitForSelector('[data-life=persistent]',{state:'attached'});
  await page.waitForSelector('#stage[data-ready=true]');
  await key('ArrowRight');
  await at('sound/listen');
  await mic.locator('button').click();
  await mic.locator('small:text("入力中")').waitFor();
  await mic.evaluate(el=>window.testTrack=el.stream.getTracks()[0]);
  await key('Escape'); await key('ArrowRight');
  await at('end/finish');
  assert.equal(await page.evaluate(()=>testTrack.readyState),'live');
  await page.locator('.meter button:enabled').waitFor({state:'attached'});
  await key('v');
  await page.locator('footer uz-spectrogram[data-active]').waitFor({state:'attached'});
  await page.locator('footer uz-spectrogram').evaluate(el=>window.footerTrack=el.stream.getTracks()[0]);
  assert.equal(await page.locator('#stop-mics').isVisible(),false);
  await page.click('#mic-controls summary');
  await page.click('#stop-mics');
  assert.equal(await page.evaluate(()=>testTrack.readyState),'ended');
  assert.equal(await page.evaluate(()=>footerTrack.readyState),'ended');
  console.log('PASS permission refusal, persistent microphone and remote stop');
  await writeFile(deck,`---
design:
  irb-input: field
globals:
  - component: irb
    trigger: i
    input: terminal
---
# Field

::: irb
:::
`);
  await page.waitForSelector('uz-irb[data-input=field]');
  await ready();
  await editor.fill('21 + 21');
  await active.locator('.run').click();
  await active.locator('.result').filter({hasText:'⇒ 42'}).waitFor();
  await key('Escape');
  await key('i');
  await ready();
  assert.equal(await active.getAttribute('data-input'),'terminal');
  console.log('PASS optional separate input field');
  assert.deepEqual(errors,[]);
} catch (e) {
  if (browser) console.error((await browser.contexts()[0].pages()[0].locator("body").innerText()).slice(-800));
  throw e;
} finally {
  await browser?.close();
  server.kill();
  await rm(dir,{recursive:true,force:true});
}
