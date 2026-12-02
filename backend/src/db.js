// Neon puts an idle database to sleep, and the first request after that can fail while it wakes up.
// This wraps a pg pool and tries such a request once more. A write is retried only when the failure
// happened before it was sent (the connection never opened), so it can never be applied twice.

const NEVER_SENT = /timeout exceeded when trying to connect|Connection terminated due to connection timeout|ECONNREFUSED|ENOTFOUND|EAI_AGAIN/;
const MAYBE_SENT = /Connection terminated unexpectedly|ECONNRESET|ETIMEDOUT|EPIPE/;

export function isRetryable(error, sql) {
  const text = `${error?.message ?? ''} ${error?.code ?? ''}`;
  if (NEVER_SENT.test(text)) return true;
  // Reading twice is harmless, so a connection that dropped mid-query may be tried again for SELECT.
  return MAYBE_SENT.test(text) && /^\s*select\b/i.test(sql);
}

/** @param pool anything with `query(sql, params)`. @param wait milliseconds before the second try. */
export function resilient(pool, { wait = 1500, sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms)) } = {}) {
  return {
    async query(sql, params) {
      try {
        return await pool.query(sql, params);
      } catch (error) {
        if (!isRetryable(error, sql)) throw error;
        await sleep(wait);
        return pool.query(sql, params);
      }
    },
  };
}
