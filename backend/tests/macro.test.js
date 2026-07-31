import "./env.js";
import { test, describe, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import path from 'node:path';
import { startTestDb, stopTestDb, resetDb, createTestUser, makeRequest, TEST_JPEG_B64, authHeaders } from './helpers.js';
import { processPhotoJob } from '../src/workers/photoWorker.js';
import { MacroEntry } from '../src/models/MacroEntry.js';
import { DailyLog } from '../src/models/DailyLog.js';

const PHOTO_DIR = process.env.PHOTO_DIR;

describe('macro tracking', () => {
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

  async function uploadPhoto(token, { mealType = 'lunch' } = {}) {
    return request
      .post('/api/macros')
      .set('Authorization', `Bearer ${token}`)
      .field('mealType', mealType)
      .attach('photo', Buffer.from(TEST_JPEG_B64, 'base64'), { filename: 'meal.jpg', contentType: 'image/jpeg' });
  }

  test('upload creates a pending macro entry', async () => {
    const res = await uploadPhoto(user.token);
    assert.equal(res.status, 201);
    assert.equal(res.body.status, 'pending');
    assert.ok(res.body.entry.id);
    assert.ok(res.body.entry.photoRef.includes('/uploads/'));
    assert.equal(res.body.entry.totals.calories, 0);
  });

  test('rejects upload without photo', async () => {
    const res = await request.post('/api/macros').set('Authorization', `Bearer ${user.token}`).field('mealType', 'lunch');
    assert.equal(res.status, 400);
  });

  test('photo worker fills estimate via vision provider and attaches to daily log', async () => {
    const created = await uploadPhoto(user.token);
    const entryId = created.body.entry.id;

    const result = await processPhotoJob({ data: { entryId } });
    assert.equal(result.model, 'mock:vision');
    assert.equal(result.totals.calories, 500);
    assert.equal(result.items.length, 3);

    const entry = await MacroEntry.findById(entryId);
    assert.equal(entry.totals.calories, 500);
    assert.ok(entry.rawLLMResponse);

    const log = await DailyLog.findOne({ userId: user.user.id });
    assert.ok(log);
    assert.ok(log.macroEntries.map(String).includes(entryId));
  });

  test('list returns today entries', async () => {
    await uploadPhoto(user.token);
    const res = await request.get('/api/macros').set('Authorization', `Bearer ${user.token}`);
    assert.equal(res.status, 200);
    assert.equal(res.body.entries.length, 1);
    assert.equal(res.body.entries[0].mealType, 'lunch');
  });

  test('user can correct totals', async () => {
    const created = await uploadPhoto(user.token);
    const entryId = created.body.entry.id;
    await processPhotoJob({ data: { entryId } });

    const res = await request
      .patch(`/api/macros/${entryId}`)
      .set('Authorization', `Bearer ${user.token}`)
      .send({ correctedTotals: { calories: 620, protein: 50, carbs: 60, fat: 20 } });
    assert.equal(res.status, 200);
    assert.equal(res.body.entry.effectiveTotals.calories, 620);
    assert.equal(res.body.entry.correctedTotals.protein, 50);
  });

  test('delete removes entry', async () => {
    const created = await uploadPhoto(user.token);
    const entryId = created.body.entry.id;
    const res = await request.delete(`/api/macros/${entryId}`).set('Authorization', `Bearer ${user.token}`);
    assert.equal(res.status, 200);
    const gone = await request.get(`/api/macros/${entryId}`).set('Authorization', `Bearer ${user.token}`);
    assert.equal(gone.status, 404);
  });

  test('users cannot access each other entries', async () => {
    const other = await createTestUser(request, { email: 'other@test.com' });
    const created = await uploadPhoto(user.token);
    const res = await request.get(`/api/macros/${created.body.entry.id}`).set('Authorization', `Bearer ${other.token}`);
    assert.equal(res.status, 404);
  });
});
