import "./env.js";
import { test, describe, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { startTestDb, stopTestDb, resetDb, createTestUser, makeRequest, authHeaders } from './helpers.js';
import { DailyLog } from '../src/models/DailyLog.js';
import { FormSession } from '../src/models/FormSession.js';

const repSummaries = [
  {
    repIndex: 0,
    minKneeAngle: 92,
    minHipAngle: 70,
    deviations: [{ name: 'torso_lean_forward', maxDeviationDeg: 8, frames: 12 }],
    rating: 'warning',
  },
  {
    repIndex: 1,
    minKneeAngle: 88,
    minHipAngle: 68,
    deviations: [],
    rating: 'good',
  },
];

describe('form sessions', () => {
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

  const payload = { exerciseType: 'squat', durationSec: 40, repCount: 2, repSummaries };

  test('create form session attaches to daily log', async () => {
    const res = await request.post('/api/form').set('Authorization', `Bearer ${user.token}`).send(payload);
    assert.equal(res.status, 201);
    assert.equal(res.body.session.exerciseType, 'squat');
    assert.equal(res.body.session.repSummaries.length, 2);

    const log = await DailyLog.findOne({ userId: user.user.id });
    assert.ok(log);
    assert.equal(log.formSessions.length, 1);
  });

  test('rejects unknown exercise type', async () => {
    const res = await request.post('/api/form').set('Authorization', `Bearer ${user.token}`).send({ ...payload, exerciseType: 'plank' });
    assert.equal(res.status, 400);
  });

  test('list and get sessions', async () => {
    await request.post('/api/form').set('Authorization', `Bearer ${user.token}`).send(payload);
    const list = await request.get('/api/form').set('Authorization', `Bearer ${user.token}`);
    assert.equal(list.body.sessions.length, 1);

    const id = list.body.sessions[0].id;
    const got = await request.get(`/api/form/${id}`).set('Authorization', `Bearer ${user.token}`);
    assert.equal(got.body.session.repCount, 2);
  });

  test('coaching endpoint returns LLM line and persists it (mock provider)', async () => {
    const created = await request.post('/api/form').set('Authorization', `Bearer ${user.token}`).send(payload);
    const id = created.body.session.id;

    const res = await request.post(`/api/form/${id}/coaching`).set('Authorization', `Bearer ${user.token}`);
    assert.equal(res.status, 200);
    assert.ok(res.body.coachingLine.length > 10);

    const session = await FormSession.findById(id);
    assert.ok(session.llmCoachingNotes.length > 10);
  });
});
