import {Parser,Language} from 'web-tree-sitter';
import {fileURLToPath} from 'node:url';
import {javascriptRanges} from './javascript-core.mjs';
await Parser.init();
const parser=new Parser();
const grammar=import.meta.resolve('tree-sitter-javascript/tree-sitter-javascript.wasm');
parser.setLanguage(await Language.load(fileURLToPath(grammar)));

export function ranges(source) {
  return javascriptRanges(parser,source);
}
