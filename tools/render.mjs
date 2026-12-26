import {chromium} from 'playwright-core';
import {readFileSync, mkdirSync} from 'node:fs';
import {join,resolve} from 'node:path';

const [root,format,out]=process.argv.slice(2);
const {width,height,frames,ogp}=JSON.parse(readFileSync(join(root,'manifest.json')));
const indices=format==='ogp' ? [frames.findIndex(f=>f.page===ogp.page && f.step===ogp.step)] :
  frames.flatMap((f,i)=>{
    const last = frames[i+1]?.page !== f.page;
    const include = format === 'pdf' ? (f.pdf ?? last) : format === 'check' || last;
    return include ? [i] : [];
  });
const viewport=format==='ogp'?{width:1200,height:630}:{width,height};
const browser=await chromium.launch({channel:'chrome',chromiumSandbox:true});
try {
  const page=await browser.newPage({viewport,serviceWorkers:'block'});
  const origin='http://127.0.0.1';
  const failures=[];
  page.on('pageerror',e=>failures.push(e.message));
  page.on('console',msg=>{if(msg.type()==='warning') console.error(msg.text())});
  await page.route('**/*',route=>{
    const url=new URL(route.request().url());
    const path=resolve(root,'.'+decodeURIComponent(url.pathname));
    if(url.origin!==origin || !path.startsWith(resolve(root)+'/')) {
      failures.push(url.href);
      return route.abort();
    }
    if (url.pathname==='/init.iife.js') return route.fulfill({body:'',contentType:'text/javascript'});
    return route.fulfill({path}).catch(()=>{ failures.push(path); return route.abort(); });
  });
  await page.addInitScript(()=>{
    window.uzumeStatic=true;
    if (navigator.mediaDevices) navigator.mediaDevices.getUserMedia=()=>{throw Error('Unexpected media request')};
  });
  await page.goto(origin+'/index.html');
  await page.addStyleTag({content:`
    #progress, nav button, #overlay, #diagnostic {display:none!important}
    * {animation:none!important;transition:none!important}
    @page {size:${width}px ${height}px;margin:0}
    @media print {
      html,body {overflow:visible; margin:0; print-color-adjust:exact}
      #stage {position:relative;inset:auto;translate:none;transform:none!important;break-after:page}
    }`});
  if (format==='png') mkdirSync(out,{recursive:true});
  for (const [number,index] of indices.entries()) {
    await page.evaluate(async ({index,format})=>{
      window.showFrame(index,true);
      await window.fitReady;
      const frame=document.querySelector('article:not([hidden])');
      if ([...frame.querySelectorAll('img')].some(img=>!img.naturalWidth)) throw Error('Missing image: '+frame.dataset.route);
      if (format==='pdf') {
        const copy=document.querySelector('#stage').cloneNode(true);
        copy.querySelectorAll('article[hidden],#overlay').forEach(el=>el.remove());
        (window.printPages??=[]).push(copy);
      }
    },{index,format});
    if (failures.length) throw Error(failures.join('\n'));
    if (format==='png' || format==='ogp') await page.screenshot({
      path:format==='png'?join(out,String(number+1).padStart(3,'0')+'.png'):out,type:'png'
    });
  }
  if (format==='pdf') {
    await page.evaluate(async ()=>{
      document.body.replaceChildren(...window.printPages);
      await document.fonts.ready;
    });
    await page.pdf({path:out,printBackground:true,preferCSSPageSize:true});
  }
} finally {
  await browser.close();
}
