// Password hashing with Node's built-in scrypt, using parameters from OWASP's password storage guidance.
import { randomBytes, scrypt, timingSafeEqual } from 'node:crypto';
import { promisify } from 'node:util';

const derive = promisify(scrypt);
const PARAMS = { N: 2 ** 15, r: 8, p: 3 };
const KEY_LENGTH = 32;

const options = ({ N, r, p }) => ({ N, r, p, maxmem: 64 * 1024 * 1024 });

/** Stored as `scrypt$N$r$p$salt$key`, so the parameters can be raised later. */
export async function hashPassword(password) {
  const salt = randomBytes(16);
  const key = await derive(password.normalize('NFKC'), salt, KEY_LENGTH, options(PARAMS));
  return ['scrypt', PARAMS.N, PARAMS.r, PARAMS.p, salt.toString('base64'), key.toString('base64')].join('$');
}

export async function verifyPassword(password, stored) {
  const [scheme, N, r, p, salt, key] = stored.split('$');
  if (scheme !== 'scrypt') return false;
  const expected = Buffer.from(key, 'base64');
  const actual = await derive(
    password.normalize('NFKC'), Buffer.from(salt, 'base64'), expected.length,
    options({ N: Number(N), r: Number(r), p: Number(p) }),
  );
  return timingSafeEqual(actual, expected);
}
