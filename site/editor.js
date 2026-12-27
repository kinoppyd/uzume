// One lazy compiler per page. Each panel has its own source, revision and preview.
let compiler;
function getCompiler() {
  if (compiler) return compiler;
  const worker = new Worker('editor/worker.js', {type:'module'});
  const pending = new Map();
  let sequence = 0;
  function fail() {
    worker.terminate();
    compiler = null;
    for (const job of pending.values()) job.reject();
    pending.clear();
  }
  function waitFor(request, timeout) {
    const timer = setTimeout(fail, timeout);
    return new Promise((resolve, reject) => {
      pending.set(request, {resolve, reject});
    }).finally(() => clearTimeout(timer));
  }
  worker.onerror = fail;
  worker.onmessage = ({data}) => {
    if (data.fatal) return fail();
    const key = data.ready ? 0 : data.request;
    pending.get(key)?.resolve(data);
    pending.delete(key);
  };
  compiler = {
    ready:waitFor(0, 60000),
    compile(params) {
      const request = ++sequence;
      worker.postMessage({...params, request});
      return waitFor(request, 10000);
    }
  };
  return compiler;
}

function bindEditor(panel, frame) {
  const input = panel.querySelector('textarea');
  const pane = panel.querySelector('pre');
  const code = pane.querySelector('code');
  const status = panel.querySelector('.edit-status');
  const reset = panel.querySelector('.reset-source');
  const original = input.value;
  const assets = JSON.parse(input.dataset.assets);
  const deck = panel.dataset.deck;
  const feature = panel.closest('.feature')?.id;
  const comments = panel.classList.contains('with-comments');
  const labels = document.querySelector('.frame-info');
  const select = document.querySelector('#layout-list');
  const initialLabels = labels?.innerHTML;
  const initialOptions = select?.innerHTML;
  const initialFrames = [...code.children].flatMap((line, i, all) =>
    line.dataset.step >= 0 && line.dataset.step !== all[i-1]?.dataset.step ? [{line:i+1}] : []);
  let frames = initialFrames, lastSource = original;
  let timer, revision = 0, composing = false, preview, previewRevision;

  pane.setAttribute('aria-hidden', 'true');
  input.addEventListener('scroll', () => {
    pane.scrollTop = input.scrollTop;
    pane.scrollLeft = input.scrollLeft;
  });
  function notice(text, error = false) {
    status.textContent = text;
    status.classList.toggle('error', error);
    input.setAttribute('aria-invalid', String(error));
  }
  function renderSource() {
    const fragment = document.createDocumentFragment();
    let index = -1;
    const active = frame.contentWindow.frameIndex ?? 0;
    input.value.split('\n').forEach((text, i, rows) => {
      if (frames[index+1]?.line === i+1) index++;
      if (i) fragment.append('\n');
      if (!text && i === rows.length - 1) return;
      const line = document.createElement('span');
      line.className = 'line' + (active === index ? ' active' : '');
      line.dataset.step = index;
      if (/^(# |\+\+\+|---|:::)/.test(text)) {
        const mark = document.createElement('b');
        mark.textContent = text;
        line.append(mark);
      } else {
        for (const part of text.split(/(\*\*.+?\*\*)/g)) {
          if (!part.startsWith('**') || !part.endsWith('**')) line.append(part);
          else {
            const strong = document.createElement('strong');
            strong.textContent = part;
            line.append(strong);
          }
        }
      }
      fragment.append(line);
    });
    code.replaceChildren(fragment);
    pane.scrollTop = input.scrollTop;
  }
  function updateControls({ogp}) {
    if (select) select.replaceChildren(...frames.map((f,i) => new Option((i+1)+' / '+f.layout, i)));
    if (!labels) return;
    labels.replaceChildren(...frames.map((f,i) => {
      const label = document.createElement('span');
      label.hidden = true;
      const pdf = f.pdf ?? (frames[i+1]?.page !== f.page);
      const selected = f.page === ogp.page && f.step === ogp.step;
      label.textContent = {
        settings:selected ? 'このステップをOGP画像に使用' : 'OGP画像の対象外',
        pdf:pdf ? 'PDFに出力' : 'PDFでは省略',
        layout:'選択されたレイアウト　' + f.layout,
        cli:'このステップのURL末尾　#' + f.page + '/' + f.step
      }[feature];
      return label;
    }));
  }
  function display(index) {
    const route = frames[index].page + '/' + frames[index].step;
    frame.contentDocument?.querySelector('#stop-mics')?.click();
    frame.srcdoc = preview.replace('<main id="stage"', () => '<main id="stage" data-initial-route="' + route + '"');
  }
  function apply(result) {
    frames = result.manifest.frames;
    // Follow the first changed line, including when a whole deck is pasted.
    let offset = 0;
    const text = input.value;
    while (offset < text.length && text[offset] === lastSource[offset]) offset++;
    const cursor = text.slice(0, Math.min(offset, input.selectionStart)).split('\n').length;
    lastSource = text;
    const current = Math.min(frame.contentWindow.frameIndex ?? 0, frames.length - 1);
    const target = frames.findLastIndex(f => f.line <= cursor);
    // Use the same player, styles, fonts, Web Components and assets as the published demo.
    const base = new URL('.', frame.src).href;
    const html = result.html.replace('<head>', () => '<head><base href="' + base + '">')
      .replace('href="fonts.css"', 'href="../shared/fonts.css"')
      .replace('src="init.iife.js"', 'src="../shared/init.iife.js"')
      .replace('<link rel="stylesheet" id="theme" href="theme.css">', () => '<style id="theme">' + result.css + '</style>');
    preview = html;
    previewRevision = revision;
    renderSource();
    updateControls(result.manifest);
    display(target < 0 ? current : target);
  }
  async function compile(version, warmup = false) {
    try {
      if (!compiler) notice('編集機能を読み込み中…');
      const service = getCompiler();
      await service.ready;
      if (version !== revision) return;
      if (warmup) {
        if (reset.disabled) notice('原稿を編集できます');
        return;
      }
      notice('更新中…');
      const data = await service.compile({deck, markdown:input.value, comments, assets});
      if (version !== revision) return;
      if (data.error) {
        notice((data.line ? data.line + '行目　' : '') + data.error, true);
        return;
      }
      apply(data);
    } catch {
      if (version === revision) notice('プレビューを更新できませんでした。編集すると再試行します。', true);
    }
  }
  function restore() {
    revision++;
    clearTimeout(timer);
    input.value = original;
    frames = initialFrames;
    lastSource = original;
    preview = null;
    reset.disabled = true;
    renderSource();
    if (labels) labels.innerHTML = initialLabels;
    if (select) select.innerHTML = initialOptions;
    frame.removeAttribute('srcdoc');
    notice('ここで原稿を編集できます');
  }
  function edit(event) {
    revision++;
    clearTimeout(timer);
    reset.disabled = input.value === original;
    renderSource();
    if (composing || event.isComposing) return;
    if (reset.disabled) return restore();
    notice(compiler ? '更新中…' : '編集機能を読み込み中…');
    timer = setTimeout(compile, 180, revision);
  }
  renderSource();
  input.addEventListener('focus', () => { if (!compiler) compile(revision, true); });
  input.addEventListener('compositionstart', () => { composing = true; clearTimeout(timer); });
  input.addEventListener('compositionend', event => { composing = false; edit(event); });
  input.addEventListener('input', edit);
  reset.onclick = restore;
  function restart() {
    const start = new URL(frame.src).hash;
    const index = frames.findIndex(f => '#' + f.page + '/' + f.step === start);
    display(Math.max(0, index));
  }
  return {input, restart, loaded() {
    if (preview && previewRevision === revision) notice('プレビューに反映しました');
  }};
}
