#!/usr/bin/env node
/**
 * LLM latency benchmark for the three synchronous text flows:
 *   (a) manual-macro "describe" mode   -> services/mealEstimator.js prompt
 *   (b) daily AI overview (combined)   -> services/overviewService.js prompt
 *   (c) form-coaching note             -> controllers/formController.js prompt
 *
 * Times the REAL Ollama endpoint with curl (node fetch caps headers at 300s,
 * which is itself a finding: slow local generations exceed it). Payloads are
 * byte-for-byte what the app sends. One warm-up call captures cold model load,
 * then N (default 10) timed runs.
 *
 * Usage: node scripts/benchmarkLlms.js [--runs=10] model1 model2 ...
 */
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { performance } from 'node:perf_hooks';
import { loadFoods } from '../src/services/foodDb.js';
import { COMBINED_SYSTEM, FORM_SYSTEM, buildCombinedPrompt } from '../src/services/prompts.js';

const RUNS = Number(process.argv.find((a) => a.startsWith('--runs='))?.split('=')[1] ?? 10);
const FLOW_FILTER = (process.argv.find((a) => a.startsWith('--flows='))?.split('=')[1] ?? '').split(',').filter(Boolean);
const OLLAMA_URL = process.env.OLLAMA_BASE_URL || 'http://127.0.0.1:11434/v1/chat/completions';
const TMP = fs.mkdtempSync(path.join(os.tmpdir(), 'bench-'));
const models = process.argv.filter((a) => !a.startsWith('-')).slice(2);
if (!models.length) models.push('qwen3:4b');

// --- describe flow payload (mirrors mealEstimator.js) ---
const MEAL_SYSTEM = `You are a meticulous nutrition calculator. You are given a user's description of a
homemade meal and a list of generic foods with per-100g macros. Estimate the macros
of the meal step by step, showing your math.

Workflow:
1. Identify each ingredient mentioned (quantities like "200g", "1 tbsp", "1 cup",
   "1 egg", "half a bowl" are hints - use sensible conversions: 1 tbsp oil ~ 14g,
   1 cup cooked rice ~ 180g, 1 egg ~ 50g, 1 roti ~ 40g, 1 scoop protein ~ 30g).
2. Match each ingredient to the closest entry in the food list. If nothing matches
   closely, pick the nearest generic food and flag it in unknownItems.
3. Compute per item: macros = grams/100 * per-100g values, and write the exact
   arithmetic as the "calculation" (e.g. "200g x 165 kcal/100g = 330 kcal").
4. Sum item macros into totals.

If the correction field is present, apply ONLY the requested changes to the
previous estimate and re-emit the full result.

Rules:
- Respond ONLY with JSON, no extra text.
- macros are whole numbers; grams are whole numbers.
- The description is not food (no dish or ingredients): items: [], totals all 0.`;
const MEAL_FOOD_BLOCK = JSON.stringify(
  loadFoods().map((f) => ({ name: f.name, kcal: f.kcal, protein: f.protein, carbs: f.carbs, fat: f.fat }))
);
const DESCRIBE_MESSAGE = `Generic foods (per 100g):\n${MEAL_FOOD_BLOCK}\nUser's description: "150g grilled chicken breast with 1 cup steamed brown rice and 1 cup broccoli, drizzled with 1 tbsp olive oil"`;

// --- form coaching flow payload (mirrors formController.js) ---
const COACH_PROMPT = `Write one or two short, direct coaching cues the user can apply on the very next rep.
Reference the specific deviation by name. Max 40 words. Reply as plain text (no JSON, no quotes).
Give actionable cues only; do not recommend seeing a professional unless the deviation is a
clear injury risk, and keep any such note to one brief line.`;
const FORM_CONTEXT = `exercise: squat
reps logged: 5
rep 0: rating=bad, deviations=[{"name":"knees_too_far_forward","frames":12},{"name":"not_deep_enough","frames":9}]
rep 1: rating=warning, deviations=[{"name":"torso_lean_forward","frames":7}]
rep 2: rating=good, deviations=[]
rep 3: rating=warning, deviations=[{"name":"knees_too_far_forward","frames":5}]
rep 4: rating=good, deviations=[]
frequent deviations: {"knees_too_far_forward":17,"not_deep_enough":9,"torso_lean_forward":7}`;

// --- overview flow payload (mirrors overviewService.js) ---
const goals = { daily: { calories: 2400, protein: 160, carbs: 260, fat: 80 } };
const entries = [
  { mealType: 'breakfast', timestamp: new Date().toISOString(), items: [{ name: 'oatmeal' }], totals: { calories: 315, protein: 6, carbs: 71, fat: 3 } },
  { mealType: 'lunch', timestamp: new Date().toISOString(), items: [{ name: 'chicken rice bowl' }], totals: { calories: 500, protein: 42, carbs: 51, fat: 10 } },
  { mealType: 'dinner', timestamp: new Date().toISOString(), items: [{ name: 'salmon salad' }], totals: { calories: 415, protein: 32, carbs: 9, fat: 28 } },
];
const sessions = [{
  date: new Date().toISOString(), notes: 'upper body',
  exercises: [
    { name: 'Bench Press', category: 'chest', sets: [{ weight: 60, reps: 8, rpe: 8, restSeconds: 120 }, { weight: 60, reps: 8, rpe: 9, restSeconds: 120 }] },
    { name: 'Barbell Row', category: 'back', sets: [{ weight: 50, reps: 10, rpe: 7, restSeconds: 90 }] },
  ],
}];
const forms = [{
  exerciseType: 'squat', repCount: 5, durationSec: 90,
  repSummaries: [
    { repIndex: 0, rating: 'bad', deviations: [{ name: 'knees_too_far_forward', frames: 12 }, { name: 'not_deep_enough', frames: 9 }] },
    { repIndex: 1, rating: 'warning', deviations: [{ name: 'torso_lean_forward', frames: 7 }] },
    { repIndex: 2, rating: 'good', deviations: [] },
    { repIndex: 3, rating: 'warning', deviations: [{ name: 'knees_too_far_forward', frames: 5 }] },
    { repIndex: 4, rating: 'good', deviations: [] },
  ],
  llmCoachingNotes: null,
}];
const OVERVIEW_MESSAGE = buildCombinedPrompt({ goals, entries, sessions, forms });

const flows = {
  describe: { system: MEAL_SYSTEM, message: DESCRIBE_MESSAGE, temperature: 0.2, maxTokens: 1400 },
  overview: { system: COMBINED_SYSTEM, message: OVERVIEW_MESSAGE, temperature: 0.4, maxTokens: 1024 },
  form: { system: FORM_SYSTEM, message: `${COACH_PROMPT}\n\n${FORM_CONTEXT}`, temperature: 0.5, maxTokens: 200 },
};

function runCurl(model, f) {
  const body = JSON.stringify({
    model,
    temperature: f.temperature,
    max_tokens: f.maxTokens,
    messages: [{ role: 'system', content: f.system }, { role: 'user', content: f.message }],
    stream: false,
  });
  const bodyFile = path.join(TMP, 'body.json');
  const outFile = path.join(TMP, 'out.json');
  fs.writeFileSync(bodyFile, body);
  const t0 = performance.now();
  execFileSync(
    'curl',
    ['-s', '-S', '-X', 'POST', OLLAMA_URL, '-H', 'Content-Type: application/json', '--max-time', '1800', '--data', `@${bodyFile}`, '-o', outFile],
    { timeout: 1800000, stdio: ['ignore', 'ignore', 'pipe'] }
  );
  const ms = performance.now() - t0;
  let outTokens = 0;
  let text = '';
  try {
    const d = JSON.parse(fs.readFileSync(outFile, 'utf8'));
    text = d.choices?.[0]?.message?.content || '';
    outTokens = d.usage?.completion_tokens || 0;
  } catch { /* non-JSON response */ }
  return { ms, text, outTokens };
}

function stats(arr) {
  const sorted = [...arr].sort((a, b) => a - b);
  const med = sorted[Math.floor(sorted.length / 2)];
  const p95 = sorted[Math.min(sorted.length - 1, Math.ceil(sorted.length * 0.95) - 1)];
  return { min: (Math.min(...arr) / 1000).toFixed(2), med: (med / 1000).toFixed(2), p95: (p95 / 1000).toFixed(2), max: (Math.max(...arr) / 1000).toFixed(2) };
}

for (const model of models) {
  console.log(`\n===== model: ${model} =====`);
  for (const [name, f] of Object.entries(flows)) {
    if (FLOW_FILTER.length && !FLOW_FILTER.includes(name)) continue;
    let cold = null;
    try {
      const r = runCurl(model, f);
      cold = (r.ms / 1000).toFixed(2);
      console.log(`[${model}] ${name} warm-up (cold load incl.): ${cold}s (out tokens: ${r.outTokens})`);
    } catch (e) {
      console.log(`[${model}] ${name} warm-up FAILED: ${String(e.message).slice(0, 120)}`);
      continue;
    }
    const times = [];
    let ok = 0;
    let tokens = 0;
    for (let i = 0; i < RUNS; i++) {
      try {
        const r = runCurl(model, f);
        ok++;
        tokens += r.outTokens;
        times.push(r.ms);
        console.log(`[${model}] ${name} run ${i + 1}: ${(r.ms / 1000).toFixed(1)}s (${r.outTokens} tok)`);
      } catch (e) {
        console.log(`[${model}] ${name} run ${i + 1} FAILED: ${String(e.message).slice(0, 120)}`);
      }
    }
    const s = stats(times);
    console.log(
      `[${model}] ${name}: ${ok}/${RUNS} ok | min=${s.min}s med=${s.med}s p95=${s.p95}s max=${s.max}s | avg out tokens=${ok ? (tokens / ok).toFixed(0) : 0}`
    );
  }
}
