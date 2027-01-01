import {DefaultRubyVM} from '@ruby/4.0-wasm-wasi/dist/browser';
import {parseFragment, serialize} from 'parse5';
import {convert} from '../../tools/html-core.mjs';
import {matchCode} from '../../tools/diff-core.mjs';
import {javascriptRanges} from '../../tools/parsers/javascript-core.mjs';

async function unpack(file) {
  const response = await fetch(file);
  if (!response.ok) throw Error(file + ' を読み込めません');
  // Some static hosts already serve .gz files with Content-Encoding: gzip.
  const bytes = new Uint8Array(await response.arrayBuffer());
  if (bytes[0] !== 0x1f || bytes[1] !== 0x8b) return new Response(bytes);
  return new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip')));
}

async function boot() {
  const [module, files] = await Promise.all([
    unpack('ruby.gz').then(r => r.arrayBuffer()).then(bytes => WebAssembly.compile(bytes)),
    unpack('sources.gz').then(r => r.text())
  ]);
  const {vm} = await DefaultRubyVM(module);
  self.files = files;
  vm.eval(`
    require 'js'
    require 'json'
    require 'fileutils'
    JSON.parse(JS.global[:files].to_s).each do |path, content|
      path = "/app/" + path
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, content)
    end
    $LOAD_PATH.unshift('/app/lib')
    require '/app/site/editor/preview'
  `);
  delete self.files;
  return vm;
}

// Only Markdown elements and the attributes generated for Uzume are previewable.
// Filter fragments before combining them with the trusted player template.
const elements = new Set('p br hr strong em b i del s sup sub a img ul ol li blockquote pre code table thead tbody tfoot tr th td h1 h2 h3 h4 h5 h6'.split(' '));
function clean(node, attrs) {
  if (!node.tagName) return;
  if (!elements.has(node.tagName) || node.namespaceURI !== 'http://www.w3.org/1999/xhtml') {
    throw Error('デモでは <' + node.tagName + '> は使えません');
  }
  node.attrs = node.attrs.filter(({name, value}) => {
    if (name === 'src' && node.tagName === 'img') {
      if (!self.assets.includes(value)) throw Error('デモに同梱されていない画像です: ' + value);
      return true;
    }
    if (name === 'class') return node.tagName === 'code' && /^language-[\w+-]+$/.test(value);
    return ['title','alt','colspan','rowspan'].includes(name) ||
      (name.startsWith('data-') && Object.hasOwn(attrs, name.slice(5)));
  });
  for (const child of node.childNodes) clean(child, {});
}
self.convertBlocks = input => {
  const request = JSON.parse(input);
  const rows = convert(request);
  if (request.operation === 'markdown') {
    for (const row of rows.flat()) {
      const root = parseFragment(row.html);
      for (const node of root.childNodes) clean(node, row.attrs);
      row.html = serialize(root);
    }
  }
  return JSON.stringify(rows);
};

let parser;
async function loadParser() {
  const library = './tree-sitter.js';
  const {Parser, Language} = await import(library);
  await Parser.init();
  parser = new Parser();
  parser.setLanguage(await Language.load('tree-sitter-javascript.wasm'));
}
self.matchBlocks = input => {
  const pair = JSON.parse(input);
  const [before, after, lang] = pair;
  const nodes = lang === 'javascript' && parser ?
    [javascriptRanges(parser, before), javascriptRanges(parser, after)] : [];
  return JSON.stringify(matchCode(pair, ...nodes));
};

const ready = boot();
ready.then(() => postMessage({ready:true}), error => postMessage({fatal:error.message}));
self.onmessage = async ({data}) => {
  const {request, deck, markdown, comments, assets} = data;
  try {
    const vm = await ready;
    if (!parser && /```(?:javascript|js)\b/.test(markdown)) await loadParser();
    Object.assign(self, {deck, markdown, comments, assets});
    const result = JSON.parse(vm.eval('Uzume::EditorPreview.compile').toString());
    if (result.html?.includes('<pre')) {
      const {paint} = await import('./paint.mjs');
      result.html = await paint(result.html, result.design, result.code);
      delete result.code;
    }
    postMessage({request, ...result});
  } catch (error) {
    postMessage({request, error:error.message});
  }
};
