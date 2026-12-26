export function form(limit) {
  return new Response(`<!doctype html><html lang="ja"><meta charset="UTF-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Uzume — コメントを送る</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#fbf6e9;color:#1b2336;font:16px/1.7 system-ui}
main{margin:8vh auto;max-width:32rem;padding:24px}b{letter-spacing:.06em}
b:before{content:"";display:inline-block;background:#dd4626;width:1em;height:1em;border-radius:50%;margin-right:.6em}
h1{font-size:1.7rem;margin:2rem 0 1rem}p{color:#475061}
textarea,button{font:inherit;padding:1rem;width:100%;border-radius:10px;border:1px solid #bbb}
button{background:#1b2336;color:white;font-weight:bold;cursor:pointer}button:disabled{opacity:.5}
output{display:block;margin-top:1rem;font-weight:bold}small{display:block;text-align:right;margin:.3rem 0 1rem}
</style><main><b>Uzume</b><h1>コメントを送る</h1>
<p>匿名で登壇者に届きます。投稿は会場で表示・記録され、後日スライドと一緒に公開されることがあります。個人情報は書かないでください。</p>
<form><textarea required rows="4" aria-label="コメント" placeholder="質問や感想をどうぞ"></textarea>
<small>0 / ${limit}</small><button>送信する</button><output aria-live="polite"></output></form></main>
<script>
const input=document.querySelector('textarea'),button=document.querySelector('button'),statusLine=document.querySelector('output');
input.oninput=()=>{document.querySelector('small').textContent=Array.from(input.value.trim()).length+' / ${limit}'};
document.querySelector('form').onsubmit=async event=>{
  event.preventDefault();
  button.disabled=input.readOnly=true;
  statusLine.textContent='送信中…';
  try {
    const res=await fetch(location.pathname+'/messages',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({message:input.value})});
    const data=await res.json();
    statusLine.textContent=res.ok?'送信しました。':data.error;
    if(res.ok){input.value='';input.oninput()}
  } catch {statusLine.textContent='通信できません。接続を確認してください。'}
  finally {button.disabled=input.readOnly=false}
};
</script></html>`,{headers:{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store',
    'Content-Security-Policy':"default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'; form-action 'none'"}});
}
