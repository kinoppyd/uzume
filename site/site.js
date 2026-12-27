const $ = selector => document.querySelector(selector);
// Keep bookmarks from the former single-page guide working.
function redirectBookmark() {
  const id = location.hash.slice(1);
  if (guideIndex.some(([slug]) => slug === id)) location.replace(id + '.html');
  if (id === 'gallery' || id.startsWith('example-')) location.replace('gallery.html#' + id);
}

if ($('#features')) {
  redirectBookmark();
  addEventListener('hashchange', redirectBookmark);
}

// An override lasts only on this page. Returning to the system color resumes automatic changes.
const palette = $('#dark-palette');
const systemTheme = matchMedia(palette.media);
const toggle = $('.theme-toggle');
let themeOverride;

function updateTheme(dark) {
  themeOverride = dark === systemTheme.matches ? null : (dark ? 'dark' : 'light');
  palette.media = themeOverride ? (dark ? 'all' : 'not all') : systemTheme.media;
  toggle.setAttribute('aria-pressed', String(dark));
  const next = dark ? 'ライト' : 'ダーク';
  toggle.title = themeOverride ? 'システム設定に戻す（' + next + '）' : next + 'テーマで確認';
  for (const frame of document.querySelectorAll('.showcase iframe')) {
    frame.contentWindow?.deckDesign?.setPreviewScheme(themeOverride);
  }
}
toggle.onclick = () => updateTheme(toggle.getAttribute('aria-pressed') !== 'true');
systemTheme.addEventListener('change', event => updateTheme(event.matches));
updateTheme(systemTheme.matches);
toggle.hidden = false;

function bindShowcase(panel) {
  const frame = panel.querySelector('iframe');
  const prev = panel.querySelector('.previous');
  const next = panel.querySelector('.next');
  const expand = panel.querySelector('.expand');
  const pane = panel.querySelector('pre');
  const lines = pane.getElementsByClassName('line');
  const editor = bindEditor(panel, frame);
  const select = $('#layout-list');
  const labels = document.querySelector('.frame-info')?.children;
  const form = $('#try-comment');

  function followSource() {
    const active = pane.querySelectorAll('.active');
    if (!active.length) return;
    const first = active[0], last = active[active.length - 1];
    if (first.offsetTop < pane.scrollTop || last.offsetTop + last.offsetHeight > pane.scrollTop + pane.clientHeight) {
      pane.scrollTop = first.offsetTop - 14;
      editor.input.scrollTop = pane.scrollTop;
    }
  }

  function attach() {
    const win = frame.contentWindow;
    if (!win.showFrame) return;
    if (themeOverride) win.deckDesign.setPreviewScheme(themeOverride);
    function sync() {
      const index = win.frameIndex;
      prev.disabled = index === 0;
      next.disabled = index === win.frameCount - 1;
      panel.querySelector('output').textContent = (index + 1) + ' / ' + win.frameCount;
      Array.from(lines).forEach(line => line.classList.toggle('active', Number(line.dataset.step) === index));
      if (document.activeElement !== editor.input) followSource();
      if (select) select.selectedIndex = index;
      Array.from(labels || []).forEach((label, i) => label.hidden = i !== index);
    }
    prev.onclick = () => win.showFrame(win.frameIndex - 1);
    next.onclick = () => win.showFrame(win.frameIndex + 1);
    // Leave deck-specific controls (IRB, microphone, comments) in the slide.
    win.document.querySelectorAll('#prev, #position, #next, #fullscreen').forEach(el => el.hidden = true);
    panel.querySelector('.restart').onclick = () => {
      if (frame.hasAttribute('srcdoc')) {
        editor.restart();
        return;
      }
      win.history.replaceState(null, '', frame.src);
      win.location.reload();
    };
    if (select) select.onchange = () => win.showFrame(select.selectedIndex, true);
    if (form) {
      form.querySelector('button').disabled = false;
      form.onsubmit = event => {
        event.preventDefault();
        const input = form.querySelector('input');
        if (!input.value.trim()) return;
        const messages = win.document.querySelector('#messages');
        const row = win.document.createElement('p');
        row.textContent = input.value.trim();
        messages.append(row);
        if (messages.childElementCount > 5) messages.firstChild.remove();
        messages.parentElement.scrollTop = messages.parentElement.scrollHeight;
        win.setTimeout(() => row.remove(), 10000);
        input.value = '';
      };
    }
    editor.loaded();
    win.addEventListener('uzume-step', sync);
    sync();
  }
  frame.addEventListener('load', attach);
  if (frame.contentDocument?.readyState === 'complete') attach();
  new ResizeObserver(followSource).observe(pane);
  // Lazy iframes may start their replay before the reader reaches the example.
  let visible = false;
  new IntersectionObserver(([entry]) => {
    if (!entry.isIntersecting) {
      visible = false;
      frame.contentDocument?.querySelector('#stop-mics')?.click();
    } else if (!visible && entry.intersectionRatio >= 0.35) {
      visible = true;
      const win = frame.contentWindow;
      if (panel.classList.contains('with-comments') && win.showFrame) {
        win.dispatchEvent(new win.CustomEvent('uzume-step', {detail:win.document.querySelector('#stage > article:not([hidden])')?.dataset.route}));
      }
    }
  }, {threshold:[0, 0.35]}).observe(frame);
  if (document.fullscreenEnabled) {
    expand.hidden = false;
    expand.onclick = () => document.fullscreenElement ? document.exitFullscreen() : frame.parentElement.requestFullscreen();
    document.addEventListener('fullscreenchange', () => {
      expand.setAttribute('aria-label', document.fullscreenElement ? '全画面を終了' : '全画面で表示');
    });
  }
}
document.querySelectorAll('.showcase').forEach(bindShowcase);

const copy = $('.copy');
function addCopy(button, code) {
  button.onclick = async () => {
    const original = button.innerHTML;
    try {
      await navigator.clipboard.writeText(code.textContent.trimEnd());
      button.textContent = 'コピー済み';
    } catch {
      const range = document.createRange();
      range.selectNodeContents(code);
      getSelection().removeAllRanges();
      getSelection().addRange(range);
      button.textContent = '選択済み';
    }
    button.disabled = true;
    setTimeout(() => { button.innerHTML = original; button.disabled = false; }, 1400);
  };
}
document.querySelectorAll('.source').forEach(panel => addCopy(panel.querySelector('.copy'), panel.querySelector('code')));
document.querySelectorAll('.guide pre, #source pre').forEach(pre => {
  const btn = copy.cloneNode(true);
  btn.setAttribute('aria-label', 'コードをコピー');
  addCopy(btn, pre.querySelector('code'));
  pre.append(btn);
});
const source = $('#source');
document.querySelectorAll('[data-source]').forEach(btn => {
  btn.onclick = () => {
    const id = btn.dataset.source;
    $('#source span').textContent = id + '/deck.md';
    const text = $('#source-' + id).textContent;
    const save = $('#source a');
    if (save.href.startsWith('blob:')) URL.revokeObjectURL(save.href);
    save.href = URL.createObjectURL(new Blob([text], {type:'text/markdown;charset=utf-8'}));
    save.download = 'deck.md';
    $('#source code').textContent = text;
    source.showModal();
    source.scrollTop = 0;
  };
});
const finder = $('#finder');
const input = finder.querySelector('input');
function search() {
  const query = input.value.trim().toLowerCase();
  const results = $('#results');
  results.replaceChildren();
  for (const [slug, title, body] of guideIndex) {
    const text = title + ' ' + body;
    const at = text.toLowerCase().indexOf(query);
    if (at < 0) continue;
    const a = document.createElement('a');
    a.href = slug + '.html';
    a.textContent = title;
    if (query) {
      const excerpt = document.createElement('span');
      excerpt.textContent = (at > 24 ? '…' : '') + text.slice(Math.max(0, at - 24), at + 65);
      a.append(excerpt);
    }
    a.onclick = () => finder.close();
    results.append(a);
  }
  if (!results.children.length) {
    const empty = document.createElement('p');
    empty.textContent = '該当する項目がありません。';
    results.append(empty);
  }
  finder.scrollTop = 0;
}
input.oninput = search;
input.onkeydown = e => {
  if (e.key === 'Enter') { e.preventDefault(); $('#results a')?.click(); }
};
$('.search').onclick = () => {
  input.value = '';
  search();
  finder.showModal();
  input.focus();
};
document.addEventListener('keydown', e => {
  if (e.target.matches('textarea, input, [contenteditable]')) return;
  if (e.key === '/' && !e.ctrlKey && !e.metaKey && !document.querySelector('dialog[open]')) {
    e.preventDefault();
    $('.search').click();
  }
});
const active = $('aside [aria-current="page"]');
if (active) active.closest('aside').scrollTop = active.offsetTop - 80;
