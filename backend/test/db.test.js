import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { isRetryable, resilient } from '../src/db.js';

const fail = (message) => Object.assign(new Error(message), {});
/** A pool that fails with [errors] one after another, then answers. */
const flaky = (...errors) => {
  const calls = [];
  return {
    calls,
    async query(sql) {
      calls.push(sql);
      if (errors.length) throw errors.shift();
      return { rows: [{ ok: true }] };
    },
  };
};
const fast = { wait: 0, sleep: async () => {} };

describe('retrying after the database wakes', () => {
  it('tries a connection that never opened once more, even for a write', async () => {
    const pool = flaky(fail('timeout exceeded when trying to connect'));
    const db = resilient(pool, fast);
    assert.deepEqual((await db.query('INSERT INTO orders VALUES ($1)', [1])).rows, [{ ok: true }]);
    assert.equal(pool.calls.length, 2);
  });

  it('retries a SELECT that dropped mid-query, but never a write that may have been applied', async () => {
    const select = flaky(fail('Connection terminated unexpectedly'));
    await resilient(select, fast).query('SELECT 1');
    assert.equal(select.calls.length, 2);

    const write = flaky(fail('Connection terminated unexpectedly'));
    await assert.rejects(resilient(write, fast).query('UPDATE orders SET status = 1'), /terminated unexpectedly/);
    assert.equal(write.calls.length, 1);
  });

  it('gives up after one retry, and never retries a real database error', async () => {
    const twice = flaky(fail('timeout exceeded when trying to connect'), fail('timeout exceeded when trying to connect'));
    await assert.rejects(resilient(twice, fast).query('SELECT 1'), /timeout/);
    assert.equal(twice.calls.length, 2);

    const duplicate = flaky(Object.assign(new Error('duplicate key'), { code: '23505' }));
    await assert.rejects(resilient(duplicate, fast).query('INSERT INTO users VALUES ($1)'), /duplicate key/);
    assert.equal(duplicate.calls.length, 1);
  });

  it('knows which errors are worth another try', () => {
    assert.equal(isRetryable(fail('connect ECONNREFUSED 1.2.3.4:5432'), 'INSERT x'), true);
    assert.equal(isRetryable(fail('syntax error'), 'SELECT x'), false);
    assert.equal(isRetryable(undefined, 'SELECT x'), false);
  });
});
