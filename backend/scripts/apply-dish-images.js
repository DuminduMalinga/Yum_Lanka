// Updates the restaurant JSON to use the files in assets/images/dishes.
import { readdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { applyDishImages, FOLDER } from './dish-images.js';

const path = (p) => fileURLToPath(new URL(`../../${p}`, import.meta.url));
const LARGE_BYTES = 300 * 1024;

const jsonPath = path('assets/data/restaurants.json');
const raw = readFileSync(jsonPath, 'utf8');
const catalog = JSON.parse(raw);
const files = readdirSync(path(FOLDER)).filter((name) => !name.endsWith('.md') && !name.startsWith('.'));

const result = applyDishImages(catalog, files);

if (result.missing.length > 0) {
  console.error(`Nothing changed. These files are used by the menus but are gone:\n  ${result.missing.join('\n  ')}`);
  console.error('Put them back, or restore assets/data/restaurants.json from Git.');
  process.exit(1);
}

if (result.changed > 0) {
  const json = `${JSON.stringify(catalog, null, 2)}\n`;
  writeFileSync(jsonPath, raw.includes('\r\n') ? json.replaceAll('\n', '\r\n') : json);
}

console.log(`${result.matched} of ${result.total} dishes have their own image (${result.changed} menu entries updated).`);
if (result.unmatched.length > 0) {
  console.warn(`Not used, because the name or type doesn't match the list: ${result.unmatched.join(', ')}`);
}
const large = files.filter((name) => statSync(path(FOLDER + name)).size > LARGE_BYTES);
if (large.length > 0) {
  console.warn(`Over 300 KB, so worth compressing: ${large.join(', ')}`);
}
