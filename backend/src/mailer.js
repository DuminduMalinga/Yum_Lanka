// Sends email through Resend (https://resend.com). Off until RESEND_API_KEY and MAIL_FROM are set.

/** Returns `send({ to, subject, text, html })`, or null when email isn't set up. */
export function mailerConfig(env) {
  const { RESEND_API_KEY: key, MAIL_FROM: from } = env;
  if (!key || !from) return null;
  return async ({ to, subject, text, html }) => {
    const res = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ from, to: [to], subject, text, html }),
      signal: AbortSignal.timeout(8000),
    });
    // Only the status is reported: the response and request may contain addresses and codes.
    if (!res.ok) throw new Error(`Email provider answered ${res.status}`);
  };
}
