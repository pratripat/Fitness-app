import "./env.js";
import { test, describe, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { startTestDb, stopTestDb, resetDb, createTestUser, makeRequest, TEST_JPEG_B64 } from './helpers.js';
import { processPhotoJob } from '../src/workers/photoWorker.js';
import { AIOverview } from '../src/models/AIOverview.js';

describe('AI overviews (unified)', () => {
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

  test('combined daily overview reasons across macro+workout+form data', async () => {
    // Seed macro data (mock vision provider).
    const up = await request
      .post('/api/macros')
      .set('Authorization', `Bearer ${user.token}`)
      .field('mealType', 'lunch')
      .attach('photo', Buffer.from(TEST_JPEG_B64, 'base64'), { filename: 'meal.jpg', contentType: 'image/jpeg' });
    await processPhotoJob({ data: { entryId: up.body.entry.id } });

    // Seed workout.
    await request.post('/api/workouts').set('Authorization', `Bearer ${user.token}`).send({
      notes: 'Leg day',
      exercises: [{ name: 'Squat', sets: [{ weight: 100, reps: 5, restSeconds: 120 }] }],
    });

    // Seed form session.
    await request.post('/api/form').set('Authorization', `Bearer ${user.token}`).send({
      exerciseType: 'squat',
      repCount: 1,
      repSummaries: [{ repIndex: 0, minKneeAngle: 92, deviations: [], rating: 'good' }],
    });

    const res = await request
      .get('/api/overview')
      .set('Authorization', `Bearer ${user.token}`)
      .query({ type: 'daily', scope: 'combined' });
    assert.equal(res.status, 200);
    assert.equal(res.body.cached, false);
    assert.ok(res.body.overview.generatedText.length > 20);
    assert.equal(res.body.overview.model, 'mock:llm');
    assert.equal(res.body.overview.scope, 'combined');

    // Second call returns cached.
    const cached = await request.get('/api/overview').set('Authorization', `Bearer ${user.token}`).query({ type: 'daily', scope: 'combined' });
    assert.equal(cached.body.cached, true);

    // Force regenerates.
    const forced = await request.get('/api/overview').set('Authorization', `Bearer ${user.token}`).query({ type: 'daily', scope: 'combined', force: '1' });
    assert.equal(forced.body.cached, false);
  });

  test('macro-scoped overview reflects daily total against goals', async () => {
    // Set goals, log a mock meal (500 kcal), then request macro overview.
    await request.patch('/api/auth/me').set('Authorization', `Bearer ${user.token}`).send({
      macroGoals: { daily: { calories: 2000, protein: 150, carbs: 200, fat: 60 } },
    });
    const up = await request
      .post('/api/macros')
      .set('Authorization', `Bearer ${user.token}`)
      .field('mealType', 'dinner')
      .attach('photo', Buffer.from(TEST_JPEG_B64, 'base64'), { filename: 'meal.jpg', contentType: 'image/jpeg' });
    await processPhotoJob({ data: { entryId: up.body.entry.id } });

    const res = await request.get('/api/overview').set('Authorization', `Bearer ${user.token}`).query({ type: 'daily', scope: 'macro' });
    assert.equal(res.status, 200);
    assert.equal(res.body.overview.scope, 'macro');
  });

  test('overview record stores model + timestamps', async () => {
    await request.get('/api/overview').set('Authorization', `Bearer ${user.token}`).query({ type: 'weekly', scope: 'workout' });
    const doc = await AIOverview.findOne({ userId: user.user.id });
    assert.ok(doc);
    assert.equal(doc.type, 'weekly');
    assert.equal(doc.model, 'mock:llm');
    assert.ok(doc.generatedAt);
  });
});
