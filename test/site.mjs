import assert from 'node:assert/strict';
import {execFileSync, spawn} from 'node:child_process';
import {mkdtemp, rm, readFile} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {chromium} from 'playwright-core';

const dir = await mkdtemp(join(tmpdir(), 'uzume-site-'));
const server = spawn('ruby', ['-run','-e','httpd',dir,'-b','127.0.0.1','-p','0']);
let browser;
try {
  const url = await new Promise((resolve, reject) => {
    server.on('exit', () => reject(new Error('Static server stopped')));
    server.stderr.on('data', chunk => {
      const match = chunk.toString().match(/port=(\d+)/);
      if (match) resolve('http://127.0.0.1:' + match[1] + '/project/');
    });
  });
  const out = join(dir,'project');
  execFileSync(process.env.UZUME_EXE || 'bin/uzume', ['site', '-o', out]);
  browser = await chromium.launch({channel:'chrome', chromiumSandbox:true,
    args:['--use-fake-device-for-media-stream','--use-fake-ui-for-media-stream']});
  const page = await browser.newPage({reducedMotion:'reduce', colorScheme:'dark'});
  page.setDefaultTimeout(8000);
  const errors = [];
  const editorRequests = [];
  const editorWorkers = [];
  page.on('worker', worker => {
    if (worker.url().endsWith('/editor/worker.js')) editorWorkers.push(worker.url());
  });
  page.on('request', r => { if (r.url().includes('/editor/')) editorRequests.push(r.url()); });
  page.on('pageerror', e => errors.push(e.message));
  page.on('response', r => {if (r.status() >= 400) errors.push(r.url());});
  await page.goto(url);
  const intro = page.frameLocator('#intro');
  const palette = () => page.evaluate(() =>
    ['body', '.preview', '.catalog a', '#finder', 'header'].map(selector => {
      const style = getComputedStyle(document.querySelector(selector));
      return [style.color, style.backgroundColor];
    }));
  await intro.locator('#stage[data-ready][data-scheme="dark"]').waitFor();
  const dark = await palette();
  await page.emulateMedia({colorScheme:'light'});
  await intro.locator('#stage[data-scheme="light"]').waitFor();
  const light = await palette();
  light.forEach((colors, i) => assert.notDeepEqual(colors, dark[i]));
  assert.equal(light[0][1], 'rgb(253, 252, 249)');
  assert.equal(dark[0][1], 'rgb(22, 20, 22)');
  assert.equal(editorRequests.length, 0);
  const toggle = page.getByRole('button', {name:'ダークテーマ'});
  assert.equal(await toggle.getAttribute('aria-pressed'), 'false');
  await toggle.click();
  await intro.locator('#stage[data-scheme="dark"]').waitFor();
  assert.deepEqual(await palette(), dark);
  assert.equal(await toggle.getAttribute('aria-pressed'), 'true');
  const cover = page.locator('[data-deck=intro]');
  const terminal = page.locator('[data-deck=intro-terminal]');
  const stars = terminal.frameLocator('iframe');
  const originalStars = await readFile('site/intro-terminal/deck.md','utf8');
  assert.equal(await terminal.locator('textarea').inputValue(), originalStars);
  await stars.locator('#stage[data-ready][data-scheme=dark]').waitFor();
  assert.equal(await stars.locator('article:visible li').count(),5);
  const originalCover = await cover.locator('textarea').inputValue();
  const editedCover = originalCover.replace('Uzumeの機能', 'Uzumeを試す');
  await cover.locator('textarea').fill(editedCover);
  await intro.locator('article:visible h1').filter({hasText:'Uzumeを試す'}).waitFor();
  if (process.env.UZUME_REQUIRE_EDITOR_WASM) {
    assert.ok(editorRequests.some(url=>url.endsWith('/compiler.gz')));
    assert.ok(!editorRequests.some(url=>url.endsWith('/ruby.gz')));
  }
  await intro.locator('#stage[data-scheme="dark"]').waitFor();
  assert.match(await intro.locator('.layout:visible').evaluate(el => getComputedStyle(el).backgroundImage), /intro\/assets\/iwato.svg/);
  await cover.locator('[data-source]').click();
  assert.equal(await page.textContent('#source code'), editedCover);
  await page.keyboard.press('Escape');
  // Pause on the step event so checks don't race a short animation on slower machines.
  await page.emulateMedia({reducedMotion:'no-preference'});
  const advance = async (transition, selector, inspect) => {
    await intro.locator('#stage').evaluate(() => window.addEventListener('uzume-step', window.Uzume.pause, {once:true}));
    await cover.locator('.next').click();
    const paused = intro.locator('#stage[data-paused] article:visible');
    assert.equal(await paused.evaluate(el => JSON.parse(el.dataset.plan).motion.transition), transition);
    if (selector) assert.ok(await paused.locator(selector).count(), selector);
    if (inspect) await inspect(paused);
    await paused.evaluate(() => window.Uzume.finish());
  };
  await advance('morph', '[data-unit=char]');
  await advance('slide', '[data-key=dots] [data-unit=char]');
  assert.equal(await intro.locator('article:visible li').count(), 6);
  await advance('wipe', 'samp[data-unit=line]');
  const highlighted = intro.locator('article:visible samp.marked');
  assert.equal(await highlighted.textContent(), 'dot_count = rows * cols');
  assert.ok(await highlighted.locator('i').count());
  await advance('morph', '[data-ast]', async paused => {
    const colors = await paused.evaluate(frame => {
      for (const a of document.getAnimations()) a.currentTime=a.effect.getTiming().duration/2;
      const line=frame.querySelector('samp.marked[data-n="3"]');
      const expression=line.querySelector('[data-ast]');
      const mark=line.querySelector('.morph-mark');
      return {
        numbers:[...frame.querySelectorAll('samp')].map(el=>el.dataset.n),
        text:expression.textContent,
        syntax:new Set([...expression.querySelectorAll('i')].map(el=>getComputedStyle(el).color)).size,
        marked:getComputedStyle(mark).backgroundColor!=='rgba(0, 0, 0, 0)' &&
          mark.getBoundingClientRect().right>=expression.getBoundingClientRect().right-1
      };
    });
    assert.deepEqual(colors.numbers,['1','2','3']);
    assert.equal(colors.text,'rows * cols');
    assert.ok(colors.syntax>=2 && colors.marked);
  });
  assert.equal(await highlighted.textContent(), 'puts rows * cols');
  assert.equal(await intro.locator('.morph-mark, [data-ast]').count(),0);
  await advance('zoom');
  assert.equal(await cover.locator('output').textContent(), '6 / 8');
  const consoleDemo = intro.locator('article:visible uz-irb');
  await consoleDemo.locator('textarea').fill('6 * 7');
  await consoleDemo.locator('textarea').press('Enter');
  await consoleDemo.locator('.result').filter({hasText:'42'}).waitFor();
  await advance('fade');
  await advance('morph');
  assert.equal(await cover.locator('output').textContent(), '8 / 8');
  await intro.locator('article:visible strong').filter({hasText:'コメント'}).waitFor();
  await page.emulateMedia({reducedMotion:'reduce'});
  for (let i = 8; i > 2; i--) await cover.locator('.previous').click();
  await toggle.press('Enter');
  await intro.locator('#stage[data-scheme="light"]').waitFor();
  assert.deepEqual(await palette(), light);
  assert.equal(await cover.locator('textarea').inputValue(), editedCover);
  assert.equal(await page.textContent('#intro + .controls output'), '2 / 8');
  // Editing and playing one home demo must leave the other at its current step.
  assert.equal(await terminal.locator('output').textContent(), '1 / 4');
  const editedStars = originalStars.replace('Rubyで星の階段を描く','星を並べる');
  await terminal.locator('textarea').fill(editedStars);
  await stars.locator('article:visible h1').filter({hasText:'星を並べる'}).waitFor();
  await stars.locator('#stage[data-ready][data-scheme=dark]').waitFor();
  assert.equal(await stars.locator('article:visible li').first().evaluate(el => getComputedStyle(el).listStyleType),'none');
  await terminal.locator('.next').click();
  assert.equal(await stars.locator('article:visible samp.marked').textContent(), '  puts "★" * (i + 1)');
  await terminal.locator('.next').click();
  assert.equal(await stars.locator('article:visible li').first().textContent(), '★★★★★');
  await terminal.locator('.next').click();
  const starsIRB = stars.locator('article:visible uz-irb');
  await starsIRB.locator('textarea').fill('"★" * 3');
  await starsIRB.locator('textarea').press('Enter');
  await starsIRB.locator('.result').filter({hasText:'★★★'}).waitFor();
  await terminal.locator('[data-source]').click();
  assert.equal(await page.textContent('#source code'), editedStars);
  await page.keyboard.press('Escape');
  await terminal.locator('.reset-source').click();
  await stars.locator('article:visible h1').filter({hasText:'Rubyで星の階段を描く'}).waitFor();
  assert.equal(await terminal.locator('textarea').inputValue(), originalStars);
  assert.equal(await cover.locator('textarea').inputValue(), editedCover);
  assert.equal(await cover.locator('output').textContent(),'2 / 8');
  for (const width of [375, 768, 1280]) {
    await page.setViewportSize({width,height:840});
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), width);
    const a = await cover.boundingBox(), b = await terminal.boundingBox();
    assert.ok(width === 375 ? b.y >= a.y + a.height : b.x >= a.x + a.width);
  }
  await page.keyboard.press('/');
  await page.fill('#finder input', 'zoom');
  await page.emulateMedia({colorScheme:'dark'});
  await intro.locator('#stage[data-scheme="dark"]').waitFor();
  assert.deepEqual(await palette(), dark);
  assert.equal(await page.textContent('#intro + .controls output'), '2 / 8');
  assert.equal(await page.inputValue('#finder input'), 'zoom');
  await page.click('#finder button');
  await toggle.click();
  await intro.locator('#stage[data-scheme="light"]').waitFor();
  assert.deepEqual(await palette(), light);
  await cover.locator('.reset-source').click();
  await intro.locator('article:visible h1').filter({hasText:'Uzumeの機能'}).waitFor();
  assert.equal(await cover.locator('textarea').inputValue(), originalCover);
  await intro.locator('#stage[data-scheme="light"]').waitFor();
  await page.reload();
  await intro.locator('#stage[data-scheme="dark"]').waitFor();
  assert.equal(await toggle.getAttribute('aria-pressed'), 'true');
  await page.keyboard.press('/');
  await page.fill('#finder input', 'zoom');
  await page.click('#results a[href="images.html"]');
  assert.equal(page.url(), url + 'images.html');
  await page.click('#images [data-source]');
  assert.equal(await page.textContent('#source code'), await readFile('examples/design/images.md','utf8'));
  await page.keyboard.press('Escape');
  await page.click('.next');
  assert.match(await page.locator('.line.active').first().textContent(), /zoom=stripe/);
  await page.click('header a[href="layouts.html"]');
  const view = page.frameLocator('#preview-layouts');
  await view.locator('#stage[data-ready][data-scheme="light"]').waitFor();
  await toggle.click();
  await toggle.click();
  assert.equal(await view.locator('#stage').getAttribute('data-scheme'), 'light');
  await page.selectOption('#layout-list', {index:8});
  await view.locator('article[data-layout="compare"]:visible').waitFor();
  assert.match(await page.locator('.line.active').first().textContent(), /layout=compare/);
  await page.click('.next');
  assert.equal(await page.locator('#layout-list').evaluate(el => el.selectedIndex), 9);
  assert.match(await page.locator('.line.active').first().textContent(), /layout=terminal/);
  for (const width of [375, 768, 1320]) {
    await page.setViewportSize({width,height:840});
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), width);
  }
  await page.click('header a[href="index.html#features"]');
  const urls = await page.locator('.catalog a').evaluateAll(links => links.map(link => link.href));
  assert.equal(new Set(urls).size, 32);
  assert.equal(editorWorkers.length, 1);
  const demos = new Set();
  await page.setViewportSize({width:375,height:840});
  for (const href of urls) {
    await page.goto(href);
    const panel = page.locator('.feature .showcase').first();
    const example = panel.frameLocator('iframe');
    await example.locator('#stage[data-ready]').waitFor();
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), 375, href);
    const id = await panel.getAttribute('data-deck');
    demos.add(id);
    for (const block of await page.locator('.guide pre code[class^="language-"]').all()) {
      assert.ok(await block.locator('samp i').count(), href);
    }
    if (id === 'guide-cli') {
      const code = page.locator('.guide pre code.language-sh').first();
      const command = 'bin/uzume lint my-talk/deck.md --json';
      const source = await code.textContent();
      assert.ok(source.includes(command));
      assert.ok((await readFile(join(out, 'search.js'), 'utf8')).includes(command));
      const colors = () => code.locator('i').evaluateAll(tokens =>
        [...new Set(tokens.map(t => getComputedStyle(t).color))]);
      const darkColors = await colors();
      await toggle.click();
      const lightColors = await colors();
      assert.ok(darkColors.length >= 3 && lightColors.length >= 3);
      assert.notDeepEqual(lightColors, darkColors);
      await toggle.click();
      await page.evaluate(() => Object.defineProperty(navigator, 'clipboard', {
        value:{writeText(text) { window.copied = text; }}
      }));
      await page.locator('.guide pre .copy').first().click();
      assert.equal(await page.evaluate(() => window.copied), source.trimEnd());
    }
    if (id === 'guide-code' || id === 'guide-insert') {
      const nested = page.locator('.guide pre code.language-markdown samp').filter({
        hasText:id === 'guide-code' ? '<%= current_user.name %>' : 'a.map { |n| n * 2 }'
      });
      assert.ok(await nested.locator('i').count() > 1, id);
    }
    const deck = join(out, 'decks', id, 'deck.md');
    assert.equal(await panel.locator('code').textContent(), await readFile(deck,'utf8'), id);
    assert.equal(await panel.locator('.line.active').first().getAttribute('data-step'), '0', id);
    const editor = panel.locator('textarea');
    const before = await editor.inputValue();
    const originalCount = await panel.locator('output').textContent();
    await editor.fill(before.replace(/^# /m, '# 編集版 '));
    await page.waitForFunction(() => !document.querySelector('.edit-status').textContent.includes('…'));
    assert.equal(await page.textContent('.edit-status'), 'プレビューに反映しました', id);
    await example.locator('#stage[data-ready]').waitFor();
    assert.match(await example.locator('article:visible').innerText(), /編集版/, id);
    assert.equal(await panel.locator('output').textContent(), originalCount, id);
    if (id === 'guide-morph') {
      const modes = await example.locator('article').evaluateAll(rows =>
        rows.flatMap(a => Object.values(JSON.parse(a.dataset.plan).code || {}).map(c => c.mode)));
      assert.deepEqual(modes, ['ast','ast']);
    }
    if (id === 'guide-images') assert.ok(await example.locator('img').first().evaluate(img => img.naturalWidth > 0));
    if (id === 'guide-code') await example.locator('samp.marked i').first().waitFor();
    if (id === 'guide-comments') {
      assert.equal(await example.locator('#comment-mode').count(), 0);
      assert.equal(await example.locator('#comments').getAttribute('data-mode'), 'overlay');
      await page.emulateMedia({reducedMotion:'no-preference'});
      const text = '試してみます <b>test</b>';
      await page.fill('#try-comment input', text);
      await page.click('#try-comment button');
      assert.equal(await example.locator('#messages p').textContent(), text);
      assert.equal(await example.locator('#messages p').evaluate(el => getComputedStyle(el).animationName), 'comment-scroll');
      const duration = await example.locator('#messages p').evaluate(el => el.getAnimations()[0].effect.getTiming().duration);
      assert.ok(duration >= 4500 && duration <= 6000);
      await page.emulateMedia({reducedMotion:'reduce'});
    }
    if (id === 'guide-replay') await example.getByText('紫かな？').waitFor();
    if (id === 'guide-microphone') {
      const mic = example.locator('uz-spectrogram:visible');
      await mic.locator('small:text("停止中")').waitFor();
      await mic.locator('button').click();
      await mic.locator('small:text("入力中")').waitFor();
      await mic.evaluate(el => window.parent.testTrack = el.stream.getTracks()[0]);
    }
    if (id === 'guide-irb') {
      const irb = example.locator('uz-irb[data-state=idle]:visible');
      await irb.locator('.screen').click();
      await page.keyboard.type('6 * 7');
      assert.equal(await irb.locator('textarea').inputValue(), '6 * 7');
      await page.keyboard.press('Enter');
      await irb.locator('.result').filter({hasText:'42'}).waitFor();
    }
    await panel.locator('.next').click();
    assert.equal(await panel.locator('.line.active').first().getAttribute('data-step'), '1', id);
    if (id === 'guide-irb') {
      await panel.locator('.next').click();
      const field = example.locator('uz-irb[data-input=field]:visible');
      await field.locator('textarea').fill('7 * 6');
      await field.locator('.run').click();
      await field.locator('.result').filter({hasText:'42'}).waitFor();
    }
    if (id === 'guide-microphone') {
      await page.waitForFunction(() => window.testTrack.readyState === 'ended');
      await page.click('.example-links a[href="#guide-microphone-footer"]');
      const footer = page.locator('[data-deck="guide-microphone-footer"]');
      const preview = footer.frameLocator('iframe');
      await preview.locator('#stage[data-ready]').waitFor();
      const draft = footer.locator('textarea');
      const source = await readFile('site/demos/microphone-footer.md','utf8');
      assert.equal(await draft.inputValue(), source);
      await draft.fill(source.replace(/^# /m, '# 編集したフッター '));
      await preview.locator('article:visible h1').filter({hasText:'編集したフッター'}).waitFor();
      const meter = preview.locator('footer uz-spectrogram');
      const bar = meter.locator('.plot button:enabled');
      await bar.click();
      await preview.locator('footer uz-spectrogram[data-active]').waitFor({state:'attached'});
      await meter.evaluate(el => window.parent.footerTrack = el.stream.getTracks()[0]);
      await footer.locator('.next').click();
      assert.equal(await footer.locator('output').textContent(), '2 / 2');
      assert.equal(await meter.evaluate(el => el.stream.getTracks()[0] === window.parent.footerTrack), true);
      assert.equal(await page.evaluate(() => window.footerTrack.readyState), 'live');
      assert.equal(await panel.locator('output').textContent(), '2 / 2');
      assert.equal(await editor.inputValue(), before.replace(/^# /m, '# 編集版 '));
      await panel.scrollIntoViewIfNeeded();
      await page.evaluate(() => window.scrollTo(0,0));
      await page.waitForFunction(() => window.footerTrack.readyState === 'ended');
    }
    if (id === 'guide-replay') await example.getByText('当たった！').waitFor();
    if (id === 'guide-pdf') assert.match(await page.innerText('.frame-info'), /PDFでは省略/);
    if (id === 'guide-settings') {
      await panel.locator('.next').click();
      assert.match(await page.innerText('.frame-info'), /このステップをOGP画像に使用/);
    }
    const remaining = await panel.locator('iframe').evaluate(frame => {
      const win = frame.contentWindow;
      return win.frameCount - win.frameIndex - 1;
    });
    for (let i = 0; i < remaining; i++) await panel.locator('.next').click();
    assert.ok(await panel.locator('.next').isDisabled(), id);
    await panel.locator('.previous').click();
    assert.ok(await panel.locator('.next').isEnabled(), id);
  }
  assert.equal(demos.size, urls.length);
  if (process.env.UZUME_REQUIRE_EDITOR_WASM) {
    assert.ok(!editorRequests.some(url=>url.endsWith('/ruby.gz')), 'Unexpected CRuby fallback in a guide demo');
  }
  await page.goto(url + 'syntax.html');
  const scratch = page.locator('.editor-body textarea');
  const stage = page.frameLocator('iframe');
  const initial = await scratch.inputValue();
  const sample = '# 日本語の原稿\n\n+++\n\n**追記**\n\n---\n# 別のページ';
  await scratch.fill(sample);
  await stage.getByText('日本語の原稿').first().waitFor();
  await page.locator('.controls output').filter({hasText:'1 / 3'}).waitFor();
  await page.click('.next');
  await stage.locator('article:visible strong').getByText('追記').waitFor();
  await scratch.fill(sample.replace('追記','変更'));
  await stage.locator('article:visible strong').getByText('変更').waitFor();
  assert.equal(await page.textContent('.controls output'), '2 / 3');
  await page.click('.restart');
  await stage.locator('article:visible').getByText('日本語の原稿').waitFor();
  await scratch.fill('# test\n\n![](https://example.org/not-in-deck.png)');
  await page.waitForFunction(() => document.querySelector('.edit-status').textContent.includes('同梱されていない画像'));
  await scratch.fill(sample.replace('追記','変更'));
  await page.waitForFunction(() => !document.querySelector('.edit-status.error'));
  await page.locator('.controls output').filter({hasText:'1 / 3'}).waitFor();
  await page.click('[data-source]');
  assert.equal(await page.textContent('#source code'), sample.replace('追記','変更'));
  await page.keyboard.press('Escape');
  await scratch.fill('# a\n+++ replace(missing)\n\nb');
  await page.locator('.edit-status.error').waitFor();
  assert.match(await page.textContent('.edit-status'), /2行目/);
  await stage.locator('article:visible').getByText('日本語の原稿').waitFor();
  await scratch.fill('# test\n\n<script>window.parent.testBad = true</script>');
  await page.waitForFunction(() => document.querySelector('.edit-status').textContent.includes('<script>'));
  assert.ok(editorRequests.some(url=>url.endsWith('/ruby.gz')));
  assert.equal(await page.evaluate(() => window.testBad), undefined);
  await scratch.fill('# 復帰');
  await scratch.press('/');
  await stage.getByText('復帰/').waitFor();
  await page.click('.reset-source');
  assert.equal(await scratch.inputValue(), initial);
  await stage.locator('article:visible').getByText('コーヒーを淹れる').waitFor();
  assert.equal(await page.locator('iframe').getAttribute('srcdoc'), null);
  await page.setViewportSize({width:1320,height:840});
  await page.goto(url + '#images');
  await page.waitForURL(url + 'images.html');
  await page.click('header a[href="gallery.html"]');
  await toggle.click();
  assert.equal(await toggle.getAttribute('aria-pressed'), 'false');
  const workersBeforeGallery = editorWorkers.length;
  const panels = page.locator('#gallery .showcase');
  assert.equal(await panels.count(), 6);
  assert.equal(await page.locator('#gallery iframe').count(), 6);
  for (const panel of await panels.all()) {
    const id = await panel.getAttribute('data-deck');
    const example = panel.frameLocator('iframe');
    await panel.evaluate(el => el.scrollIntoView({block:'center'}));
    await example.locator('#stage[data-ready]').waitFor();
    assert.equal(await panel.locator('code').textContent(), await readFile('examples/' + id + '/deck.md','utf8'));
    assert.equal(await example.locator('body').evaluate(el => el.ownerDocument.location.pathname), '/project/decks/' + id + '/index.html');
    assert.equal(await example.locator('#next').isVisible(), false);
    await panel.locator('.line.active').first().waitFor();
    assert.ok(await panel.locator('.line.active').first().evaluate(line => {
      const pane = line.closest('pre');
      return line.offsetTop >= pane.scrollTop && line.offsetTop < pane.scrollTop + pane.clientHeight;
    }), id);
    const draft = panel.locator('textarea');
    const heading = await panel.locator('.line.active').filter({hasText:/^# /}).first().textContent();
    await draft.fill((await draft.inputValue()).replace(heading, heading.replace('# ', '# 編集済み ')));
    await panel.locator('.edit-status').filter({hasText:'反映しました'}).waitFor();
    await example.locator('#stage[data-ready]').waitFor();
    await example.locator('article:visible h1').filter({hasText:'編集済み'}).waitFor();
    if (id === 'advanced') assert.match(await example.locator('#theme').textContent(), /@keyframes reveal/);
    if (id === 'demo') {
      await example.locator('article[data-route="steps/first"]:visible').waitFor();
      await example.locator('article[data-route="steps/first"] h1').click();
      await page.keyboard.press('ArrowRight');
      await example.locator('article[data-route="steps/code"]:visible').waitFor();
      assert.equal(await panel.locator('output').textContent(), '3 / 7');
      assert.match(await panel.locator('.line.active').first().textContent(), /\+\+\+ .*#code/);
    }
    if (id === 'live') {
      await example.locator('button[data-trigger="i"]').click();
      await example.locator('#overlay uz-irb:visible textarea').waitFor();
      await page.keyboard.press('Escape');
      for (let step = 0; step < 2; step++) await panel.locator('.next').click();
      const mic = example.locator('uz-spectrogram:visible');
      await mic.locator('small:text("停止中")').waitFor();
      await mic.locator('button').click();
      await mic.locator('small:text("入力中")').waitFor();
      await mic.evaluate(el => window.parent.testTrack = el.stream.getTracks()[0]);
    }
    if (id === 'motion') {
      await panel.evaluate(el => el.scrollIntoView({block:'start'}));
      await page.waitForFunction(() => window.testTrack.readyState === 'ended');
      await example.getByText('この変数には何が入りますか？').waitFor();
      await panel.locator('.next').click();
      await example.getByText('同じ式が移動した！').waitFor();
      await page.setViewportSize({width:375,height:840});
      await panel.locator('.restart').click();
      await example.getByText('この変数には何が入りますか？').waitFor();
      assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), 375);
    }
  }
  assert.equal(await page.textContent('#example-demo output'), '3 / 7');
  assert.equal(editorWorkers.length, workersBeforeGallery + 1);
  const first = page.locator('#example-demo');
  const second = page.locator('#example-design');
  await first.locator('textarea').fill('# 新しい例\n+++ replace(missing)\n\n本文');
  await second.locator('textarea').fill('# もう一つの原稿');
  await first.locator('.edit-status.error').waitFor();
  await second.frameLocator('iframe').getByText('もう一つの原稿').waitFor();
  assert.equal(await first.locator('output').textContent(), '3 / 7');
  await first.locator('.reset-source').click();
  await first.frameLocator('iframe').getByText('Rubyの配列', {exact:true}).first().waitFor();
  assert.equal(await first.locator('textarea').inputValue(), await readFile('examples/demo/deck.md','utf8'));
  assert.equal(await second.locator('textarea').inputValue(), '# もう一つの原稿');
  await second.locator('[data-source]').click();
  assert.equal(await page.textContent('#source code'), '# もう一つの原稿');
  await page.keyboard.press('Escape');
  assert.equal(page.context().pages().length, 1);
  const touch = await browser.newPage({hasTouch:true, viewport:{width:900,height:550}});
  for (const viewer of [page, touch]) {
    await viewer.goto(url + 'decks/design/index.html');
    await viewer.locator('#stage[data-ready]').waitFor();
    const bar = viewer.locator('footer .meter .plot button:enabled');
    assert.equal(await bar.getAttribute('aria-label'), 'マイクを開始（M）');
    if (viewer === page) {
      await bar.hover();
      assert.notEqual(await bar.evaluate(el => getComputedStyle(el,'::after').content), 'none');
      await bar.click();
    } else await bar.tap();
    await viewer.locator('#mic-notice:text("マイクを開始しました")').waitFor();
    assert.equal(await bar.getAttribute('aria-label'), 'マイクを停止（M）');
    if (viewer === page) await viewer.keyboard.press('m');
    else await bar.tap();
    await viewer.locator('#mic-notice:text("マイクを停止しました")').waitFor();
    assert.equal(await viewer.evaluate(() => window.frameIndex), 0);
  }
  await touch.close();
  const bar = page.locator('footer .meter .plot button');
  await bar.press('Space');
  await page.locator('#mic-notice:text("マイクを開始しました")').waitFor();
  await bar.press('Enter');
  await page.locator('#mic-notice:text("マイクを停止しました")').waitFor();
  assert.equal(await page.evaluate(() => window.frameIndex), 0);
  assert.deepEqual(errors, []);
  console.log('PASS site: independent Ruby Swiss and Ruby Terminal intros, 6 independent gallery editors, 32 standalone feature pages, system and preview themes, subpath, navigation, search, sources, layouts, inline examples, IRB, mic teardown and comment replay');
} finally {
  await browser?.close();
  server.kill();
  await rm(dir, {recursive:true, force:true});
}
