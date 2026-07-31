import "./env.js";
import { test, describe, before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { startTestDb, stopTestDb, resetDb, createTestUser, makeRequest } from './helpers.js';

describe('auth', () => {
  let request;
  before(async () => {
    await startTestDb();
    request = makeRequest();
  });
  after(stopTestDb);
  beforeEach(resetDb);

  test('health check responds ok', async () => {
    const res = await request.get('/api/health');
    assert.equal(res.status, 200);
    assert.equal(res.body.ok, true);
    assert.equal(res.body.service, 'fittrack-ai-backend');
  });

  test('signup returns token + user', async () => {
    const res = await request.post('/api/auth/signup').send({ email: 'a@test.com', password: 'password123', name: 'Alice' });
    assert.equal(res.status, 201);
    assert.ok(res.body.token);
    assert.equal(res.body.user.email, 'a@test.com');
    assert.equal(res.body.user.name, 'Alice');
    assert.equal(res.body.user.passwordHash, undefined);
  });

  test('duplicate signup rejected', async () => {
    await createTestUser(request);
    const res = await request.post('/api/auth/signup').send({ email: 'user@test.com', password: 'password123' });
    assert.equal(res.status, 409);
  });

  test('short password rejected', async () => {
    const res = await request.post('/api/auth/signup').send({ email: 'a@test.com', password: 'short' });
    assert.equal(res.status, 400);
  });

  test('login succeeds with correct password', async () => {
    await createTestUser(request);
    const res = await request.post('/api/auth/login').send({ email: 'user@test.com', password: 'password123' });
    assert.equal(res.status, 200);
    assert.ok(res.body.token);
  });

  test('login fails with wrong password', async () => {
    await createTestUser(request);
    const res = await request.post('/api/auth/login').send({ email: 'user@test.com', password: 'wrongpassword' });
    assert.equal(res.status, 401);
  });

  test('me requires auth', async () => {
    const res = await request.get('/api/auth/me');
    assert.equal(res.status, 401);
  });

  test('me returns user', async () => {
    const { token } = await createTestUser(request);
    const res = await request.get('/api/auth/me').set('Authorization', `Bearer ${token}`);
    assert.equal(res.status, 200);
    assert.equal(res.body.user.email, 'user@test.com');
  });

  test('update profile sets macro goals', async () => {
    const { token } = await createTestUser(request);
    const res = await request.patch('/api/auth/me').set('Authorization', `Bearer ${token}`).send({
      macroGoals: {
        daily: { calories: 2200, protein: 160, carbs: 220, fat: 70 },
        weekly: { calories: 15400 },
      },
    });
    assert.equal(res.status, 200);
    assert.equal(res.body.user.macroGoals.daily.calories, 2200);
    assert.equal(res.body.user.macroGoals.weekly.calories, 15400);
  });
});
