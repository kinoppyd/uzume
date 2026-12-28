import {fileURLToPath} from 'node:url';
import sharp from 'sharp';

// Keep the entire mark inside the central square even in cropped previews.
const mark = fileURLToPath(new URL('../site/mark.svg', import.meta.url));
const background = '#fdfcf9';
const logo = await sharp(mark, {density: 288}).resize(480, 420, {fit: 'inside'}).png().toBuffer();
await sharp({create: {width: 1200, height: 630, channels: 3, background}})
  .composite([{input: logo, gravity: 'centre'}])
  .png().toFile(process.argv[2]);
