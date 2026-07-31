#!/usr/bin/env node
/**
 * Vision LLM accuracy eval harness.
 *
 * Loads scripts/vision_ground_truth.json and runs each case through the
 * configured vision provider (VISION_PROVIDER=gemini|groq|mock), then reports
 * per-case and aggregate macro-estimation error.
 *
 * Ground truth notes:
 *  - The included cases use "fixture": "mock" so the harness runs end-to-end
 *    with no API key (mock returns a canned 500 kcal / 42g protein meal).
 *  - To eval a real provider, add cases with "image": "relative/path.jpg"
 *    (real photos of known meals) and set GEMINI_API_KEY / GROQ_API_KEY.
 *
 * Usage:
 *   node scripts/evalVision.js                # uses VISION_PROVIDER (default gemini)
 *   VISION_PROVIDER=mock node scripts/evalVision.js
 *   VISION_PROVIDER=gemini node scripts/evalVision.js --max-calorie-error 0.25
 *
 * Exit code 1 if mean calorie error exceeds the threshold.
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createVisionClient } from '../src/services/vision/index.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const MAX_CALORIE_ERROR = Number(process.argv.find((a) => a.startsWith('--max-calorie-error='))?.split('=')[1] ?? 0.3);

const cases = JSON.parse(fs.readFileSync(path.join(__dirname, 'vision_ground_truth.json'), 'utf8'));
const provider = (process.env.VISION_PROVIDER || 'gemini').toLowerCase();
const vision = createVisionClient();

function totalsSum(expected) {
  return expected.items.reduce(
    (acc, it) => {
      acc.calories += it.calories;
      acc.protein += it.protein;
      acc.carbs += it.carbs;
      acc.fat += it.fat;
      return acc;
    },
    { calories: 0, protein: 0, carbs: 0, fat: 0 }
  );
}

function absPctErr(got, want) {
  if (!want) return 0;
  return Math.abs(got - want) / want;
}

async function runCase(c) {
  let result;
  if (c.fixture === 'mock') {
    result = await vision.estimateMeal({ imageBase64: '', mimeType: 'image/jpeg' });
  } else if (c.image) {
    const buf = fs.readFileSync(path.join(__dirname, c.image));
    result = await vision.estimateMeal({ imageBase64: buf.toString('base64') });
  } else {
    throw new Error(`case ${c.id} needs "fixture": "mock" or an "image" path`);
  }
  const got = result.json;
  const want = c.expected;
  const wantTotals = c.expected.totals || totalsSum(c.expected);
  const gotTotals = got.totals || totalsSum(got);
  const metrics = {
    calorieErr: absPctErr(gotTotals.calories, wantTotals.calories),
    proteinErr: absPctErr(gotTotals.protein, wantTotals.protein),
    carbsErr: absPctErr(gotTotals.carbs, wantTotals.carbs),
    fatErr: absPctErr(gotTotals.fat, wantTotals.fat),
    itemCountErr: Math.abs((got.items || []).length - want.items.length),
  };
  return { c, got, metrics };
}

const rows = [];
for (const c of cases) rows.push(await runCase(c));

console.log(`Vision eval · provider=${provider} · ${rows.length} cases\n`);
console.log('case                    cal%err  protein%err  carbs%err  fat%err  items');
for (const r of rows) {
  const m = r.metrics;
  console.log(
    `${r.c.id.padEnd(22)} ${(m.calorieErr * 100).toFixed(1).padStart(7)}%  ${(m.proteinErr * 100).toFixed(1).padStart(10)}%  ${(m.carbsErr * 100).toFixed(1).padStart(9)}%  ${(m.fatErr * 100).toFixed(1).padStart(7)}%  ${(m.itemCountErr === 0 ? 'ok' : `+${m.itemCountErr}`)}`
  );
}
const meanCal = rows.reduce((s, r) => s + r.metrics.calorieErr, 0) / rows.length;
const meanProtein = rows.reduce((s, r) => s + r.metrics.proteinErr, 0) / rows.length;
console.log(`\nmean calorie error: ${(meanCal * 100).toFixed(1)}%  mean protein error: ${(meanProtein * 100).toFixed(1)}%`);
console.log(`threshold: ${(MAX_CALORIE_ERROR * 100).toFixed(0)}%  -> ${meanCal <= MAX_CALORIE_ERROR ? 'PASS' : 'FAIL'}`);
process.exit(meanCal <= MAX_CALORIE_ERROR ? 0 : 1);
