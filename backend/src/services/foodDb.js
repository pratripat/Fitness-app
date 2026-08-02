import { readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

let cache = null;

export function loadFoods() {
  if (!cache) {
    cache = JSON.parse(readFileSync(path.join(__dirname, '../data/foods.json'), 'utf8'));
  }
  return cache;
}

function tokens(q) {
  return String(q)
    .toLowerCase()
    .replace(/[^a-z0-9 ]/g, ' ')
    .split(/\s+/)
    .filter(Boolean);
}

/**
 * Rank foods by how many query tokens appear in the name/aliases.
 * Prefix matches score higher than substring matches.
 */
export function searchFoods(query, limit = 10) {
  const qTokens = tokens(query);
  if (!qTokens.length) return [];

  const scored = [];
  for (const food of loadFoods()) {
    const haystack = [food.name, ...(food.aliases || [])].map((s) => s.toLowerCase());
    let score = 0;
    for (const t of qTokens) {
      if (haystack.some((h) => h === t)) score += 3;
      else if (haystack.some((h) => h.startsWith(t))) score += 2;
      else if (haystack.some((h) => h.includes(t))) score += 1;
    }
    if (score > 0) scored.push({ food, score });
  }

  return scored
    .sort((a, b) => b.score - a.score)
    .slice(0, limit)
    .map(({ food }) => food);
}

export function toPublic(food) {
  return {
    name: food.name,
    kcalPer100g: food.kcal,
    proteinPer100g: food.protein,
    carbsPer100g: food.carbs,
    fatPer100g: food.fat,
  };
}
