import {readFileSync} from 'node:fs';
import {createHighlighter,bundledLanguages} from 'shiki';
import {highlight} from './highlight-core.mjs';

const [frames,design,code]=JSON.parse(readFileSync(0,'utf8'));
const highlighter=await createHighlighter({themes:['github-light','github-dark'],langs:[]});
if(design.guide){
  const {default:markdown}=await import('./guide-markdown.mjs');
  await highlighter.loadLanguage('ruby','erb','yaml',markdown);
  // Keep comments and orange identifiers legible against the guide's surfaces.
  highlighter.getTheme('github-dark').colorReplacements['#6a737d']='#A0ABB6';
  highlighter.getTheme('github-light').colorReplacements['#e36209']='#AC4700';
}
process.stdout.write(JSON.stringify(await highlight(frames,design,highlighter,bundledLanguages,code)));
