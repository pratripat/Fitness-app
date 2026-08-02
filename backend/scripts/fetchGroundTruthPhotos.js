#!/usr/bin/env node
/**
 * Fetch freely-licensed (Wikimedia Commons) food photos for the vision eval
 * ground-truth set. Downloads the best filename-matching bitmap for each dish.
 * Simple 2-3 word queries, 1.5s delay between requests, retry on 429.
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const outDir = path.join(__dirname, 'ground_truth_photos');
fs.mkdirSync(outDir, { recursive: true });

const dishes = [
  'grilled chicken rice',
  'oatmeal banana',
  'salmon salad avocado',
  'scrambled eggs toast',
  'peanut butter toast',
  'greek yogurt granola',
  'spaghetti marinara',
  'fried rice',
  'beef burger',
  'peanut butter apple',
  'banana smoothie',
  'dal tadka',
  'paneer butter masala',
  'idli sambar',
  'cereal milk bowl',
  'salmon asparagus quinoa',
  'turkey sandwich',
  'chicken tikka',
  'tofu stir fry',
  'margherita pizza',
];

const api = (query) =>
  `https://commons.wikimedia.org/w/api.php?action=query&generator=search&gsrsearch=${encodeURIComponent(
    `filetype:bitmap ${query}`
  )}&gsrnamespace=6&gsrlimit=6&prop=imageinfo&iiprop=url|extmetadata&iiurlwidth=1000&format=json&origin=*`;

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function getJson(url, retries = 3) {
  for (let i = 0; i < retries; i++) {
    const res = await fetch(url);
    if (res.status === 429) {
      await sleep(4000 + i * 2000);
      continue;
    }
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const text = await res.text();
    try {
      return JSON.parse(text);
    } catch {
      await sleep(4000);
    }
  }
  throw new Error('rate limited');
}

async function download(url, dest) {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  const buf = Buffer.from(await res.arrayBuffer());
  fs.writeFileSync(dest, buf);
  return buf.length;
}

const results = [];
for (const [i, dish] of dishes.entries()) {
  const slug = dish.replace(/[^a-z0-9]+/gi, '_').replace(/^_|_$/g, '');
  if (i > 0) await sleep(1500);
  try {
    const data = await getJson(api(dish));
    const pages = Object.values(data?.query?.pages || {});
    if (!pages.length) {
      results.push({ dish, file: null, err: 'no results' });
      console.log(`NO  ${dish}`);
      continue;
    }
    const jpeg = pages.find((p) => /\.jpe?g$/i.test(p.title));
    const candidate = jpeg || pages[0];
    const info = candidate.imageinfo?.[0];
    const url = info?.thumburl || info?.url;
    const ext = path.extname(new URL(url).pathname).toLowerCase() || '.jpg';
    const dest = path.join(outDir, `${slug}${ext}`);
    const size = await download(url, dest);
    results.push({ dish, file: path.basename(dest), size, title: candidate.title });
    console.log(`OK  ${slug}  (${(size / 1024).toFixed(0)}KB)  <- ${candidate.title.slice(0, 70)}`);
  } catch (e) {
    results.push({ dish, file: null, err: e.message });
    console.log(`ERR ${slug}  ${e.message}`);
  }
}

fs.writeFileSync(path.join(outDir, '_manifest.json'), JSON.stringify(results, null, 2));
console.log(`\n${results.filter((r) => r.file).length}/${dishes.length} downloaded`);
