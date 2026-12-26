import {chromium} from 'playwright-core';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {cp,mkdtemp,readFile,writeFile,rm} from 'node:fs/promises';
import {join} from 'node:path';
import {tmpdir} from 'node:os';

const root=await mkdtemp(join(tmpdir(),'uzume-layouts-'));
const out=join(root,'slides');
const deck=join(root,'deck.md');
let browser;
try {
  const source=await readFile('examples/layouts/deck.md','utf8');
  await cp('examples/layouts/assets',join(root,'assets'),{recursive:true});
  browser=await chromium.launch({channel:'chrome',chromiumSandbox:true});
  for (const theme of ['ruby-swiss','ruby-terminal']) {
    await writeFile(deck, source.replace('ruby-swiss',theme)+`
--- {layout=split margin=standard ratio=4:8}
# Ink

Fixed
{: #fixed}

\`\`\`ruby
a = 1
\`\`\`
{: #code}

+++ replace(code)

\`\`\`ruby
a = [
  1,
  2,
  3
]
\`\`\`

+++ remove(code)

+++ reset
# Reset

Tiny

\`\`\`ruby
1
\`\`\`
`);
    execFileSync(process.env.UZUME_EXE || 'bin/uzume',['build',deck,'-o',out]);
    const page=await browser.newPage({viewport:{width:1920,height:1080}});
    const errors=[];
    page.on('pageerror',e=>errors.push(e.message));
    await page.route('**/*',route=>{
      const {pathname}=new URL(route.request().url());
      if (pathname==='/init.iife.js') return route.fulfill({body:'',contentType:'text/javascript'});
      return route.fulfill({path:join(out,pathname)});
    });
    await page.addInitScript(()=>{window.uzumeStatic=true});
    await page.goto('http://127.0.0.1/index.html');
    const measurements=await page.evaluate(async()=>{
      const report=[];
      for (let i=0;i<window.frameCount;i++) {
        window.showFrame(i,true);
        await window.fitReady;
        const frame=document.querySelector('article:not([hidden])');
        const rect=sel=>frame.querySelector(sel)?.getBoundingClientRect();
        const code=frame.querySelector('pre');
        report.push({
          id:frame.dataset.route.split('/')[0], layout:frame.dataset.layout, overflow:frame.dataset.overflow,
          width:rect('aside')?.width, reserved:rect('.block.code')?.height,
          size:code && getComputedStyle(code).fontSize,
          images:[...frame.querySelectorAll('img')].map(el=>[el.offsetWidth,el.offsetHeight]),
          columns:[...frame.querySelectorAll('.loose .block')].map(el=>el.offsetLeft)
        });
      }
      return report;
    });
    assert.equal(measurements.length,27);
    for (const row of measurements.slice(0,23)) {
      assert.equal(row.layout,row.id);
      assert.ok(!row.overflow,theme+' overflow '+row.id);
      for (const [w,h] of row.images) assert.ok(w>150 && h>100,theme+' '+row.id+' '+[w,h]);
    }
    assert.equal(new Set(measurements[6].columns).size,3);
    assert.equal(measurements[5].width,728);
    assert.deepEqual(measurements[12].images,[[1920,1080]]);
    assert.ok(Math.abs(measurements[23].width - ((1680 + 32) / 3 - 32)) < 0.02);
    assert.ok(measurements[23].reserved > 240);
    assert.equal(measurements[23].reserved,measurements[24].reserved);
    assert.equal(measurements[23].reserved,measurements[25].reserved);
    assert.equal(measurements[23].size,measurements[26].size);
    assert.deepEqual(errors,[]);
    console.log('PASS '+theme+' 23 layouts, media, gutters and step fitting');
    await page.close();
  }
} finally {
  await browser?.close();
  await rm(root,{recursive:true,force:true});
}
