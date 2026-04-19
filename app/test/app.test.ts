import { describe, it, expect } from 'vitest';
import request from 'supertest';
import { buildApp } from '../src/app.js';

describe('app', () => {
  const app = buildApp();

  it('GET /healthz returns ok', async () => {
    const res = await request(app).get('/healthz');
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ status: 'ok' });
  });

  it('POST /items validates payload', async () => {
    const res = await request(app).post('/items').send({ id: 'BAD ID', name: 'x' });
    expect(res.status).toBe(400);
  });

  it('POST /items creates, GET /items/:id returns it', async () => {
    const created = await request(app).post('/items').send({ id: 'one', name: 'first' });
    expect(created.status).toBe(201);

    const fetched = await request(app).get('/items/one');
    expect(fetched.status).toBe(200);
    expect(fetched.body).toEqual({ id: 'one', name: 'first' });
  });

  it('rejects invalid ids', async () => {
    const res = await request(app).get('/items/BAD ID');
    expect(res.status).toBe(400);
  });

  it('does not leak x-powered-by header', async () => {
    const res = await request(app).get('/healthz');
    expect(res.headers['x-powered-by']).toBeUndefined();
  });
});
