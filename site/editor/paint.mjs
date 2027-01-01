import {createHighlighterCore} from 'shiki/core';
import {createOnigurumaEngine} from 'shiki/engine/oniguruma';
import wasm from 'shiki/wasm';
import light from 'shiki/themes/github-light.mjs';
import dark from 'shiki/themes/github-dark.mjs';
import ruby from 'shiki/langs/ruby.mjs';
import javascript from 'shiki/langs/javascript.mjs';
import erb from 'shiki/langs/erb.mjs';
import bash from 'shiki/langs/bash.mjs';
import yaml from 'shiki/langs/yaml.mjs';
import haml from 'shiki/langs/haml.mjs';
import json from 'shiki/langs/json.mjs';
import shellsession from 'shiki/langs/shellsession.mjs';
import {highlight} from '../../tools/highlight-core.mjs';

const highlighter = createHighlighterCore({
  themes:[light, dark], langs:[ruby, javascript, erb, bash, yaml, haml, json, shellsession], engine:createOnigurumaEngine(wasm)
});
export async function paint(html, config, code) {
  const engine = await highlighter;
  const langs = Object.fromEntries(engine.getLoadedLanguages().map(lang => [lang,true]));
  return (await highlight([html], config, engine, langs, [code]))[0];
}
