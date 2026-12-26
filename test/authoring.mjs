import {chromium} from 'playwright-core';
import assert from 'node:assert/strict';
import {execFileSync, spawn} from 'node:child_process';
import {once} from 'node:events';
import {mkdtemp,readFile,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';

const cli = process.env.UZUME_EXE || 'bin/uzume';
const deck = 'talks/uzume/deck.md';
const dir = await mkdtemp(join(tmpdir(),'uzume-talk-'));
const server = spawn(cli,['present',deck,'--port','0'],{stdio:['ignore','pipe','inherit']});
let browser;
try {
  const [line] = await once(server.stdout,'data',{signal:AbortSignal.timeout(20000)});
  const url = line.toString().match(/http:\/\/\S+/)[0];
  browser = await chromium.launch({channel:'chrome',chromiumSandbox:true});
  const page = await browser.newPage({reducedMotion:'reduce'});
  page.setDefaultTimeout(8000);
  await page.goto(url);
  await page.waitForSelector('#stage[data-ready=true]');
  assert.equal(await page.locator('article:visible h1 br').count(),2);
  const key = k=>page.keyboard.press(k);
  const consoleView = page.locator('#overlay uz-irb');
  const input = consoleView.locator('textarea');
  const examples = consoleView.locator('.examples button');
  const ready = ()=>consoleView.locator('small:text("待機中")').waitFor();
  for (let i=0;i<4;i++) await key('ArrowRight');
  await key('i');
  await ready();
  assert.equal(await examples.count(),4);
  const results = ['[1, 2, 3]', '[1, 2, 3]', '[2, 4, 6]', '[1, 2, 3]'];
  for (const [i,result] of results.entries()) {
    await examples.nth(i).click();
    assert.equal(await input.inputValue(),await examples.nth(i).textContent());
    assert.equal(await consoleView.locator('.command').count(),i);
    await key('Enter');
    const row=consoleView.locator('.result').nth(i);
    await row.waitFor();
    assert.equal(await row.textContent(),'⇒ '+result);
  }
  await input.fill('draft');
  await key('Escape');
  await key('ArrowRight');
  await key('i');
  await ready();
  assert.equal(await examples.count(),0);
  assert.equal(await input.inputValue(),'draft');
  await input.fill('');
  await key('Escape');
  for (let i=0;i<5;i++) await key('ArrowRight');
  await key('i');
  await ready();
  await examples.click();
  assert.equal(await input.inputValue(),'[1, 2, 3].map { |n| n > 1 }');
  await key('Enter');
  await consoleView.getByText('⇒ [false, true, true]').waitFor();
  console.log('PASS heading breaks, IRB insertion, explicit evaluation and frame changes');

  execFileSync(cli,['export','pdf',deck,'-o',dir]);
  const pdf = await readFile(join(dir,'deck.pdf'),'latin1');
  assert.equal(pdf.match(/\/Type\s*\/Page\b/g)?.length,8);
  console.log('PASS 7 slides with 8 PDF pages');
} finally {
  server.kill();
  await browser?.close();
  await rm(dir,{recursive:true,force:true});
}
