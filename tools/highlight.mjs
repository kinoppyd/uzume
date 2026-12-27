import {readFileSync} from 'node:fs';
import {createHighlighter,bundledLanguages} from 'shiki';
import {highlight} from './highlight-core.mjs';

const [frames,design]=JSON.parse(readFileSync(0,'utf8'));
const highlighter=await createHighlighter({themes:['github-light','github-dark'],langs:[]});
process.stdout.write(JSON.stringify(await highlight(frames,design,highlighter,bundledLanguages)));
