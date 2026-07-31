import "./env.js";
import { test, describe, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { startTestDb, stopTestDb, resetDb, createTestUser, makeRequest, TEST_JPEG_B64 } from './helpers.js';
import { processPhotoJob } from '../src/workers/photoWorker.js';
import { getDailyLogPopulated } from '../src/services/dailyLogService.js';

describe('unified daily log', () => {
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

  test('one daily log aggregates macro + workout + form writes for the same day', async () => {
    // Macro
    const up = await request
      .post('/api/macros')
      .set('Authorization', `Bearer ${user.token}`)
      .field('mealType', 'breakfast')
      .attach('photo', Buffer.from(TEST_JPEG_B64, 'base64'), { filename: 'meal.jpg', contentType: 'image/jpeg' });
    await processPhotoJob({ data: { entryId: up.body.entry.id } });

    // Workout
    const wo = await request.post('/api/workouts').set('Authorization', `Bearer ${user.token}`).send({
      exercises: [{ name: 'Deadlift', sets: [{ weight: 140, reps: 5 }] }],
    });

    // Form
    const fs = await request.post('/api/form').set('Authorization', `Bearer ${user.token}`).send({
      exerciseType: 'deadlift',
      repCount: 3,
      repSummaries: [{ repIndex: 0, deviations: [], rating: 'good' }],
    });

    const log = await getDailyLogPopulated(user.user.id, new Date());
    assert.ok(log, 'daily log exists');
    assert.equal(log.macroEntries.length, 1);
    assert.equal(log.macroEntries[0]._id.toString(), up.body.entry.id);
    assert.equal(log.workoutSession._id.toString(), wo.body.session.id);
    assert.equal(log.formSessions.length, 1);
    assert.equal(log.formSessions[0]._id.toString(), fs.body.session.id);

    // Exactly one DailyLog per (user, day) despite three writes.
    const { DailyLog } = await import('../src/models/DailyLog.js');
    const count = await DailyLog.countDocuments({ userId: user.user.id });
    assert.equal(count, 1);
  });
});
