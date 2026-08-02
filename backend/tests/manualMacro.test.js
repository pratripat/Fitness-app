import './env.js';
import { test, describe, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { startTestDb, stopTestDb, resetDb, createTestUser, makeRequest } from './helpers.js';
import { searchFoods } from '../src/services/foodDb.js';
import { estimateFromText, normalizeEstimate } from '../src/services/mealEstimator.js';
import { MacroEntry } from '../src/models/MacroEntry.js';

describe('manual macro tracking (food search + LLM estimate)', () => {
  let request;
  let user;
  before(async () => {
    await startTestDb();
    request = makeRequest();
  });
  after(stopTestDb);
  beforeEach(async () => {
    await resetDb();
    user = await createTestUser(request);
  });

  const auth = () => ({ Authorization: `Bearer ${user.token}` });

  test('food search ranks exact name matches first', () => {
    const res = searchFoods('chicken breast');
    assert.ok(res.length > 0);
    assert.equal(res[0].name, 'chicken breast, cooked');
    const byAlias = searchFoods('chawal');
    assert.ok(byAlias.some((f) => f.name.includes('rice')));
  });

  test('GET /api/foods/search returns public shape', async () => {
    const res = await request.get('/api/foods/search').query({ q: 'rice' }).set(auth());
    assert.equal(res.status, 200);
    assert.ok(res.body.foods.length > 0);
    const f = res.body.foods[0];
    assert.ok('kcalPer100g' in f);
    assert.ok('proteinPer100g' in f);
  });

  test('GET /api/foods/search requires auth', async () => {
    const res = await request.get('/api/foods/search').query({ q: 'rice' });
    assert.equal(res.status, 401);
  });

  test('POST /api/macros/from-text estimates a meal with calculations (mock LLM)', async () => {
    const res = await request
      .post('/api/macros/from-text')
      .set(auth())
      .send({ description: '200g chicken breast pan-fried in 1 tbsp olive oil with 1 cup rice' });
    assert.equal(res.status, 200);
    const { estimate } = res.body;
    assert.ok(estimate.items.length === 3);
    assert.equal(estimate.totals.calories, 688);
    assert.ok(estimate.items.every((it) => it.calculation.length > 0));
    assert.ok(Array.isArray(estimate.unknownItems));
  });

  test('POST /api/macros/from-text requires a description', async () => {
    const res = await request.post('/api/macros/from-text').set(auth()).send({});
    assert.equal(res.status, 400);
  });

  test('POST /api/macros/manual creates an entry attached to the daily log', async () => {
    const res = await request
      .post('/api/macros/manual')
      .set(auth())
      .send({
        mealType: 'lunch',
        items: [{ name: 'chicken breast', calories: 330, protein: 62, carbs: 0, fat: 7 }],
        totals: { calories: 330, protein: 62, carbs: 0, fat: 7 },
      });
    assert.equal(res.status, 201);
    const entry = await MacroEntry.findById(res.body.entry.id);
    assert.ok(entry);
    assert.equal(entry.totals.calories, 330);
    assert.equal(entry.photoRef, null);

    const list = await request.get('/api/macros').set(auth());
    assert.equal(list.body.entries.length, 1);
  });

  test('POST /api/macros/manual rejects missing totals', async () => {
    const res = await request.post('/api/macros/manual').set(auth()).send({ items: [] });
    assert.equal(res.status, 400);
  });

  test('estimateFromText applies a correction over a previous estimate', async () => {
    const first = await estimateFromText({ description: 'rice with chicken' });
    const second = await estimateFromText({
      description: 'rice with chicken',
      previous: first,
      correction: 'the rice was 300g, not 180g',
    });
    assert.ok(second.items.length > 0);
    assert.ok(second.totals.calories > 0);
  });

  test('normalizeEstimate tolerates models that emit "kcal" instead of "calories"', () => {
    const got = normalizeEstimate(
      {
        items: [
          { name: 'chicken breast, cooked', grams: 200, per100g: { kcal: 165, protein: 31, carbs: 0, fat: 3.6 }, macros: { kcal: 330, protein: 62, carbs: 0, fat: 7.2 }, calculation: '200g x 165 kcal/100g = 330 kcal' },
        ],
        totals: { kcal: 330, protein: 62, carbs: 0, fat: 7 },
      },
      { model: 'test-model' }
    );
    assert.equal(got.totals.calories, 330);
    assert.equal(got.totals.protein, 62);
    assert.equal(got.items[0].macros.calories, 330);
    assert.equal(got.items[0].per100g.calories, 165);
  });

  test('normalizeEstimate falls back to item sums when totals omit a macro', () => {
    const got = normalizeEstimate(
      {
        items: [
          { name: 'rice', grams: 180, per100g: { calories: 130, protein: 2.7, carbs: 28, fat: 0.3 }, macros: { calories: 234, protein: 5, carbs: 50, fat: 1 } },
        ],
        totals: { protein: 5, carbs: 50, fat: 1 },
      },
      { model: 'test-model' }
    );
    assert.equal(got.totals.calories, 234);
  });

  test('normalizeEstimate carries a valid confidence and defaults otherwise', () => {
    const flagged = normalizeEstimate(
      {
        items: [{ name: 'rice', grams: 180, per100g: { calories: 130, protein: 2.7, carbs: 28, fat: 0.3 }, macros: { calories: 234, protein: 5, carbs: 50, fat: 1 } }],
        totals: { calories: 234, protein: 5, carbs: 50, fat: 1 },
        confidence: { level: 'uncertain_portion', reason: 'deep curry bowl' },
      },
      { model: 'test-model' }
    );
    assert.deepEqual(flagged.confidence, { level: 'uncertain_portion', reason: 'deep curry bowl' });

    const missing = normalizeEstimate(
      { items: [], totals: { calories: 0 }, confidence: { level: 'bogus' } },
      { model: 'test-model' }
    );
    assert.deepEqual(missing.confidence, { level: 'confident', reason: '' });
  });

  test('photo estimate persists confidence on the entry (mock vision)', async () => {
    const res = await request
      .post('/api/macros')
      .set(auth())
      .attach('photo', Buffer.from('fake-image-bytes'), 'meal.jpg');
    assert.equal(res.status, 201);
    const pendingId = res.body.entry.id;
    const entry = await MacroEntry.findById(pendingId);
    assert.ok(entry);
    assert.ok(entry.confidence);
    assert.equal(['confident', 'uncertain_portion', 'uncertain_dish'].includes(entry.confidence.level), true);

    const publicEntry = await request.get(`/api/macros/${pendingId}`).set(auth());
    assert.equal(publicEntry.status, 200);
    assert.ok('confidence' in publicEntry.body.entry);
    assert.ok('level' in publicEntry.body.entry.confidence);
  });
});
