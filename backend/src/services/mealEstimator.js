import { createLlmClient, parseJsonLlm } from './llm/client.js';
import { loadFoods } from './foodDb.js';
import { normalizeConfidence } from './vision/index.js';

const SYSTEM = `You are a meticulous nutrition calculator. You are given a user's description of a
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

const FOOD_BLOCK = (foods) =>
  `Generic foods (per 100g):\n${JSON.stringify(
    foods.map((f) => ({ name: f.name, calories: f.kcal, protein: f.protein, carbs: f.carbs, fat: f.fat }))
  )}`;

/**
 * Estimate a meal's macros from a free-text cooking description.
 *
 * @param {object} params
 * @param {string} params.description - how the meal was cooked, e.g. "200g chicken breast stir-fried in 1 tbsp oil with rice"
 * @param {object} [params.previous] - prior estimate (from a recalculate request)
 * @param {string} [params.correction] - what the user wants changed
 * @param {object} [params.ctx] - llm context overrides (tests)
 */
export async function estimateFromText({ description, previous, correction, ctx = {} } = {}) {
  const foods = loadFoods();
  const parts = [FOOD_BLOCK(foods), `\nUser's description: "${description}"`];
  if (previous && correction) {
    parts.push(`\nPrevious estimate: ${JSON.stringify(previous)}`);
    parts.push(`\nCorrection requested: "${correction}"`);
  }

  const llm = createLlmClient(ctx);
  const result = await llm.complete({
    system: SYSTEM,
    messages: [{ role: 'user', content: parts.join('\n') }],
    temperature: 0.2,
    maxTokens: 1400,
  });

  const json = parseJsonLlm(result.text);
  return normalizeEstimate(json, result);
}

function num(v) {
  const n = Number(v);
  return Number.isFinite(n) ? n : 0;
}

export function normalizeEstimate(json, result) {
  const rawItems = Array.isArray(json?.items) ? json.items : [];
  const items = rawItems.map((it) => {
    // Tolerate models that emit "kcal" instead of "calories" (observed with
    // Groq's llama-3.3-70b-versatile when the food list used "kcal").
    const p100 = it.per100g || {};
    const macros = it.macros || {};
    return {
      name: String(it.name ?? ''),
      grams: Math.round(num(it.grams)),
      per100g: {
        calories: num(p100.calories) || num(p100.kcal),
        protein: num(p100.protein),
        carbs: num(p100.carbs),
        fat: num(p100.fat),
      },
      macros: {
        calories: Math.round(num(macros.calories) || num(macros.kcal)),
        protein: Math.round(num(macros.protein)),
        carbs: Math.round(num(macros.carbs)),
        fat: Math.round(num(macros.fat)),
      },
      calculation: String(it.calculation ?? ''),
    };
  });

  const totalsRaw = json?.totals || {};
  const itemTotals = items.reduce(
    (acc, it) => {
      acc.calories += it.macros.calories;
      acc.protein += it.macros.protein;
      acc.carbs += it.macros.carbs;
      acc.fat += it.macros.fat;
      return acc;
    },
    { calories: 0, protein: 0, carbs: 0, fat: 0 }
  );
  // Prefer the model's totals, but fall back to summing items when a macro is
  // missing from the totals object (some models omit fields the prompt asked for).
  const pick = (raw, sum, key) =>
    Math.round(num(raw[key]) || (raw.kcal != null && key === 'calories' ? num(raw.kcal) : 0) || sum);
  return {
    items,
    totals: {
      calories: pick(totalsRaw, itemTotals.calories, 'calories'),
      protein: pick(totalsRaw, itemTotals.protein, 'protein'),
      carbs: pick(totalsRaw, itemTotals.carbs, 'carbs'),
      fat: pick(totalsRaw, itemTotals.fat, 'fat'),
    },
    unknownItems: Array.isArray(json?.unknownItems) ? json.unknownItems.map(String) : [],
    confidence: normalizeConfidence(json),
    model: result.model,
  };
}
