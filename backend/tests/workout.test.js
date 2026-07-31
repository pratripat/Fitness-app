import "./env.js";
import { test, describe, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { startTestDb, stopTestDb, resetDb, createTestUser, makeRequest, authHeaders } from './helpers.js';
import { DailyLog } from '../src/models/DailyLog.js';

const workout = {
  date: new Date().toISOString(),
  notes: 'Leg day',
  exercises: [
    {
      name: 'Squat',
      category: 'legs',
      sets: [
        { weight: 100, reps: 5, restSeconds: 120, rpe: 8 },
        { weight: 100, reps: 5, restSeconds: 120 },
      ],
    },
    { name: 'Deadlift', category: 'back', sets: [{ weight: 140, reps: 5, restSeconds: 180 }] },
  ],
};

describe('workout logging', () => {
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

  test('create workout session and attach to daily log', async () => {
    const res = await request.post('/api/workouts').set('Authorization', `Bearer ${user.token}`).send(workout);
    assert.equal(res.status, 201);
    assert.equal(res.body.session.exercises.length, 2);
    assert.equal(res.body.session.exercises[0].sets.length, 2);

    const log = await DailyLog.findOne({ userId: user.user.id });
    assert.ok(log);
    assert.ok(log.workoutSession);
  });

  test('list and get workout', async () => {
    const created = await request.post('/api/workouts').set('Authorization', `Bearer ${user.token}`).send(workout);
    const id = created.body.session.id;

    const list = await request.get('/api/workouts').set('Authorization', `Bearer ${user.token}`);
    assert.equal(list.body.sessions.length, 1);

    const got = await request.get(`/api/workouts/${id}`).set('Authorization', `Bearer ${user.token}`);
    assert.equal(got.status, 200);
    assert.equal(got.body.session.notes, 'Leg day');
  });

  test('update workout replaces exercises', async () => {
    const created = await request.post('/api/workouts').set('Authorization', `Bearer ${user.token}`).send(workout);
    const id = created.body.session.id;

    const res = await request
      .patch(`/api/workouts/${id}`)
      .set('Authorization', `Bearer ${user.token}`)
      .send({ notes: 'Push day', exercises: [{ name: 'Bench', sets: [{ weight: 80, reps: 8 }] }] });
    assert.equal(res.status, 200);
    assert.equal(res.body.session.notes, 'Push day');
    assert.equal(res.body.session.exercises[0].name, 'Bench');
  });

  test('delete workout', async () => {
    const created = await request.post('/api/workouts').set('Authorization', `Bearer ${user.token}`).send(workout);
    const id = created.body.session.id;
    const res = await request.delete(`/api/workouts/${id}`).set('Authorization', `Bearer ${user.token}`);
    assert.equal(res.status, 200);
    const gone = await request.get(`/api/workouts/${id}`).set('Authorization', `Bearer ${user.token}`);
    assert.equal(gone.status, 404);
  });

  test('requires auth', async () => {
    const res = await request.post('/api/workouts').send(workout);
    assert.equal(res.status, 401);
  });
});
