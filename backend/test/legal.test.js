import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import { createApp } from '../src/app.js';
import { privacyHtml, termsHtml, validSupportEmail } from '../src/legal.js';

const db = { async query() { return { rows: [] }; } };

describe('terms and privacy pages', () => {
  const start = async (options) => {
    const server = createApp(db, { logError: () => {}, ...options }).listen(0, '127.0.0.1');
    await new Promise((resolve) => server.once('listening', resolve));
    return { server, base: `http://127.0.0.1:${server.address().port}` };
  };
  let plain;
  let withEmail;
  before(async () => {
    plain = await start();
    withEmail = await start({ supportEmail: 'help@example.test' });
  });
  after(() => {
    plain.server.close();
    withEmail.server.close();
  });

  it('are public, are plain HTML with a strict policy, and cover what the app really does', async () => {
    for (const [path, words] of [
      ['/terms', [/Terms of use/, /cancel in the app until the kitchen starts/i, /PayHere/]],
      ['/privacy', [/Privacy policy/, /Delete account/, /Neon/, /Resend/, /never your Google password/, /Rider location/, /erased as soon as the order is delivered/]],
    ]) {
      const res = await fetch(plain.base + path);
      assert.equal(res.status, 200);
      assert.match(res.headers.get('content-type'), /text\/html/);
      assert.match(res.headers.get('content-security-policy'), /default-src 'none'/);
      const html = await res.text();
      assert.ok(!/<script/i.test(html));
      for (const word of words) assert.match(html, word, path);
    }
  });

  it('shows a contact address only when one is configured, and never invents one', async () => {
    assert.ok(!/mailto:/.test(await (await fetch(`${plain.base}/privacy`)).text()));
    assert.match(await (await fetch(`${withEmail.base}/privacy`)).text(), /mailto:help@example\.test/);
  });

  it('escapes the contact address and only accepts something that looks like one', () => {
    assert.ok(!privacyHtml('a"><script>x</script>@e.test').includes('<script>'));
    assert.ok(termsHtml('ok@example.test').includes('ok@example.test'));
    assert.deepEqual(['a@b.co', 'no-at', 'a b@c.de', '', undefined, 'x@y'].map(validSupportEmail), [true, false, false, false, false, false]);
  });
});
