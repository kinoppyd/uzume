// HTML5 compatibility for Kramdown output and custom layouts. No script execution.
import {readFileSync} from 'node:fs';
import {parseFragment, serialize, serializeOuter} from 'parse5';

const children = node => (node.childNodes || []).filter(n => n.tagName);
const attrs = node => Object.fromEntries(node.attrs.map(a => [a.name, a.value]));
const attr = (node, key) => node?.attrs.find(a => a.name === key)?.value;
const classes = node => (attr(node, 'class') || '').split(/\s+/);
function* elements(node) {
  for (const child of children(node)) {
    yield child;
    yield* elements(child);
  }
}
const text = node => node.nodeName === '#text' ? node.value : (node.childNodes || []).map(text).join('');
const find = (node, tag) => Array.from(elements(node)).find(n => n.tagName === tag);

function block([location, source], keys) {
  const el = children(parseFragment(source))[0];
  if (!el) return null;
  const properties = {};
  for (const key of ['id', 'slot', ...keys]) {
    const index = el.attrs.findIndex(a => a.name === key);
    if (index < 0) continue;
    const [{value}] = el.attrs.splice(index, 1);
    properties[key] = value;
    if (key === 'slot' || key === 'id') continue;
    const name = 'data-' + key;
    const existing = el.attrs.find(a => a.name === name);
    if (existing) existing.value = value;
    else el.attrs.push({name, value});
  }
  let type = 'text';
  switch (el.tagName) {
    case 'ul': case 'ol': type = 'list'; break;
    case 'pre': type = 'code'; break;
    case 'video': type = 'video'; break;
    case 'img': type = 'image'; break;
    case 'table': type = 'table'; break;
    case 'blockquote': type = 'quote'; break;
    case 'p':
      if (children(el).length === 1 && find(el, 'img') && !text(el).trim()) type = 'image';
      break;
    default: if (/^h[1-6]$/.test(el.tagName)) type = 'heading';
  }
  const result = {location, type, attrs: properties, html: serializeOuter(el)};
  if (type === 'code' && ('irb' in properties || 'irb-lines' in properties)) {
    const code = find(el, 'code');
    if (code) {
      result.language = classes(code).find(c => c.startsWith('language-'))?.slice(9);
      result.code = text(code);
    }
  }
  return result;
}

function template(source) {
  const tree = parseFragment(source);
  const roots = children(tree);
  const slots = Array.from(elements(tree)).filter(n => n.tagName === 'slot');
  return {root: roots.length === 1 ? attrs(roots[0]) : null, slots: slots.map(attrs)};
}

function frame([source, slots]) {
  const tree = parseFragment(source);
  // Only replace slots from the template, never markup in an inserted block.
  const targets = Array.from(elements(tree)).filter(n => n.tagName === 'slot');
  for (const target of targets) {
    const parent = target.parentNode;
    const content = slots[attr(target, 'name')];
    const nodes = parseFragment(parent.tagName ? parent : null, content).childNodes;
    for (const n of nodes) n.parentNode = parent;
    parent.childNodes.splice(parent.childNodes.indexOf(target), 1, ...nodes);
  }
  const html = serialize(tree);
  const images = [], blocks = [];
  for (const el of elements(parseFragment(html))) {
    if (el.tagName === 'img') images.push(attr(el, 'src') || '');
    if (el.tagName === 'video') {
      images.push(attr(el,'src') || attr(find(el,'source'),'src') || '');
      if (attr(el,'poster')) images.push(attr(el,'poster'));
    }
    if (!classes(el).includes('block') || attr(el, 'inert') !== undefined) continue;
    const code = classes(el).includes('code') && find(el, 'code');
    const language = code && classes(code).find(c => c.startsWith('language-'));
    blocks.push([attr(el, 'data-key'), attr(el, 'class'), serialize(el),
      attr(children(el)[0], 'data-match'), code ? text(code) : null, language ? language.slice(9) : '']);
  }
  return {html, images, blocks};
}

const {operation, items, keys} = JSON.parse(readFileSync(0, 'utf8'));
const handlers = {
  markdown: rows => rows.map(row => block(row, keys)).filter(Boolean),
  templates: template,
  frames: frame
};
process.stdout.write(JSON.stringify(items.map(handlers[operation])));
