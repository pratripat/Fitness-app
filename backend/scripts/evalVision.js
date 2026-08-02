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
 *   VISION_PROVIDER=gemini node scripts/evalVision.js --ground-truth=vision_ground_truth_real.json --pace=7000
 *
 *   --pace=MS  sleep between cases (hosted providers with per-minute rate caps).
 *   --timeout=MS  per-request timeout (default 90000); retries on 429/rate-limit.
 */
import 'dotenv/config';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { performance } from 'node:perf_hooks';
import { createVisionClient } from '../src/services/vision/index.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const MAX_CALORIE_ERROR = Number(process.argv.find((a) => a.startsWith('--max-calorie-error='))?.split('=')[1] ?? 0.3);
const GT_FILE =
  process.argv.find((a) => a.startsWith('--ground-truth='))?.split('=')[1] ?? 'vision_ground_truth.json';

const cases = JSON.parse(fs.readFileSync(path.join(__dirname, GT_FILE), 'utf8'));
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

function stats(arr) {
  const sorted = [...arr].sort((a, b) => a - b);
  return {
    mean: arr.reduce((s, x) => s + x, 0) / (arr.length || 1),
    median: sorted.length ? sorted[Math.floor(sorted.length / 2)] : 0,
  };
}

const REQUEST_TIMEOUT_MS = Number(process.argv.find((a) => a.startsWith('--timeout='))?.split('=')[1] ?? 90000);
const PACE_MS = Number(process.argv.find((a) => a.startsWith('--pace='))?.split('=')[1] ?? 0);

async function estimateWithTimeout(c) {
  return Promise.race([
    vision.estimateMeal({ imageBase64: c }),
    new Promise((_, reject) => setTimeout(() => reject(new Error(`REQUEST TIMEOUT after ${REQUEST_TIMEOUT_MS / 1000}s`)), REQUEST_TIMEOUT_MS)),
  ]);
}

async function runCase(c) {
  let result;
  let elapsedMs;
  if (c.fixture === 'mock') {
    result = await vision.estimateMeal({ imageBase64: '', mimeType: 'image/jpeg' });
  } else if (c.image) {
    const buf = fs.readFileSync(path.join(__dirname, c.image));
    const t0 = performance.now();
    for (let attempt = 1; ; attempt++) {
      try {
        result = await estimateWithTimeout(buf.toString('base64'));
        break;
      } catch (e) {
        if (/429|rate limit|TIMEOUT/i.test(e.message) && attempt <= 12) {
          const wait = Math.min(45, 10 + attempt * 5);
          console.log(`  [retry] ${c.id} attempt ${attempt} (${e.message.slice(0, 60)}) -> wait ${wait}s...`);
          await new Promise((r) => setTimeout(r, wait * 1000));
          continue;
        }
        throw e;
      }
    }
    elapsedMs = performance.now() - t0;
  } else {
    throw new Error(`case ${c.id} needs "fixture": "mock" or an "image" path`);
  }
  const got = result.json;
  const want = c.expected;
  const conf = got?.confidence?.level || 'unknown';
  const wantTotals = c.expected.totals || totalsSum(c.expected);
  const gotTotals = got.totals || totalsSum(got);
  const metrics = {
    calorieErr: absPctErr(gotTotals.calories, wantTotals.calories),
    proteinErr: absPctErr(gotTotals.protein, wantTotals.protein),
    carbsErr: absPctErr(gotTotals.carbs, wantTotals.carbs),
    fatErr: absPctErr(gotTotals.fat, wantTotals.fat),
    itemCountErr: Math.abs((got.items || []).length - want.items.length),
    signedCal: wantTotals.calories ? (gotTotals.calories - wantTotals.calories) / wantTotals.calories : 0,
    confidence: conf,
  };
  return { c, got, metrics, elapsedMs };
}

const rows = [];
for (const c of cases) {
  if (PACE_MS && rows.length) await new Promise((r) => setTimeout(r, PACE_MS));
  const r = await runCase(c);
  rows.push(r);
  console.log(`  case ${r.c.id}: estimated ${r.got?.totals?.calories ?? '?'} kcal (want ${r.c.expected.totals?.calories ?? '?'}) [${r.metrics.confidence}]`);
}

console.log(`Vision eval · provider=${provider} · file=${GT_FILE} · ${rows.length} cases\n`);
console.log('case                    cal%err  protein%err  carbs%err  fat%err  items   lat(s)  conf');
for (const r of rows) {
  const m = r.metrics;
  console.log(
    `${r.c.id.padEnd(22)} ${(m.calorieErr * 100).toFixed(1).padStart(7)}%  ${(m.proteinErr * 100).toFixed(1).padStart(10)}%  ${(m.carbsErr * 100).toFixed(1).padStart(9)}%  ${(m.fatErr * 100).toFixed(1).padStart(7)}%  ${m.itemCountErr === 0 ? 'ok' : `+${m.itemCountErr}`}  ${r.elapsedMs ? (r.elapsedMs / 1000).toFixed(1) : '—'}  ${m.confidence.padEnd(16)}`
  );
}

const cols = { calorieErr: 'calorie', proteinErr: 'protein', carbsErr: 'carbs', fatErr: 'fat' };
console.log('\nAggregate absolute error (mean / median), per macro:');
for (const [k, label] of Object.entries(cols)) {
  const s = stats(rows.map((r) => r.metrics[k]));
  console.log(`  ${label.padEnd(9)} mean ${(s.mean * 100).toFixed(1).padStart(6)}%   median ${(s.median * 100).toFixed(1).padStart(6)}%`);
}
const calS = stats(rows.map((r) => r.metrics.calorieErr));
const biasS = stats(rows.map((r) => r.metrics.signedCal));
console.log(`\nmean calorie error: ${(calS.mean * 100).toFixed(1)}%  median: ${(calS.median * 100).toFixed(1)}%`);
console.log(`signed calorie bias (mean got-vs-want): ${(biasS.mean * 100).toFixed(1)}%  (positive = overestimate, negative = underestimate)`);
const itemsOk = rows.filter((r) => r.metrics.itemCountErr === 0).length;
console.log(`item-count exact match: ${itemsOk}/${rows.length}`);

console.log('\nConfidence vs absolute calorie error:');
for (const lvl of ['confident', 'uncertain_portion', 'uncertain_dish', 'unknown']) {
  const subset = rows.filter((r) => r.metrics.confidence === lvl);
  if (!subset.length) continue;
  const s = stats(subset.map((r) => r.metrics.calorieErr));
  const max = Math.max(...subset.map((r) => r.metrics.calorieErr));
  console.log(
    `  ${lvl.padEnd(16)} n=${subset.length}  mean ${(s.mean * 100).toFixed(1).padStart(6)}%  median ${(s.median * 100).toFixed(1).padStart(6)}%  max ${(max * 100).toFixed(1).padStart(7)}%`
  );
}

console.log(`threshold: ${(MAX_CALORIE_ERROR * 100).toFixed(0)}%  -> ${calS.mean <= MAX_CALORIE_ERROR ? 'PASS' : 'FAIL'}`);
process.exit(calS.mean <= MAX_CALORIE_ERROR ? 0 : 1);
