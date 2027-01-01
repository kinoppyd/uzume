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

let parser;
async function loadParser() {
  const library = './tree-sitter.js';
  const {Parser, Language} = await import(library);
  await Parser.init();
  parser = new Parser();
  parser.setLanguage(await Language.load('tree-sitter-javascript.wasm'));
}
function match(pair) {
  const [before, after, lang] = pair;
  const nodes = lang === 'javascript' && parser ?
    [javascriptRanges(parser, before), javascriptRanges(parser, after)] : [];
  return matchCode(pair, ...nodes);
}
self.matchBlocks = input => JSON.stringify(match(JSON.parse(input)));

let fallback;
async function compatibility() {
  if (!fallback) fallback = import('./compatibility.mjs').then(m => m.boot(unpack));
  return fallback;
}

async function boot() {
  const resources = await unpack('resources.gz').then(r => r.json());
  let run;
  if (SPINEL_EDITOR) {
    try {
      const {spinel} = await import('./spinel.mjs');
      run = await spinel(await unpack('compiler.gz'));
    } catch (error) {
      console.warn('Spinel unavailable', error);
    }
  }
  if (!run) await compatibility();
  return async data => {
    if (run) {
      try {
        let result = await run(JSON.stringify([data,resources]));
        if (result.pairs) {
          if (!parser && result.pairs.some(pair => pair[2] === 'javascript')) await loadParser();
          result = await run(JSON.stringify([data,resources,result.pairs.map(match)]));
        }
        if (!result.compatibility) return result;
      } catch (error) {
        console.warn('Spinel preview failed', error);
      }
    }
    if (!parser && /```(?:javascript|js)\b/.test(data.markdown)) await loadParser();
    return (await compatibility())(data, resources);
  };
}

const ready = boot();
ready.then(() => postMessage({ready:true}), error => postMessage({fatal:error.message}));
self.onmessage = async ({data}) => {
  const {request} = data;
  try {
    const compile = await ready;
    const result = await compile(data);
    if (result.html?.includes('<pre') && result.code?.length !== 0) {
      const {paint} = await import('./paint.mjs');
      result.html = await paint(result.html, result.design, result.code);
    }
    delete result.code;
    postMessage({request, ...result});
  } catch (error) {
    postMessage({request, error:error.message});
  }
};
