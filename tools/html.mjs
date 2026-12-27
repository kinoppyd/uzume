import {readFileSync} from 'node:fs';
import {convert} from './html-core.mjs';

process.stdout.write(JSON.stringify(convert(JSON.parse(readFileSync(0, 'utf8')))));
