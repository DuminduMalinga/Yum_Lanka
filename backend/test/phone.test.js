import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { normalizePhone } from '../src/phone.js';

describe('Sri Lankan phone numbers', () => {
  it('are stored one way however they were typed', () => {
    for (const typed of ['0771234567', '077 123 4567', '077-123-4567', '+94771234567', '+94 77 123 4567', '94771234567', '0094771234567', '+94 (0) 77 123 4567', ' (077) 1234567 ']) {
      assert.equal(normalizePhone(typed), '+94 77 123 4567', typed);
    }
    assert.equal(normalizePhone('0112 345 678'), '+94 11 234 5678');
  });

  it('refuses what is not a Sri Lankan number', () => {
    for (const typed of ['', '12', '077123456', '07712345678', '+1 415 555 2671', '+94 07 1234567', 'abc', '077 123 4567 ext 2', null, undefined, 771234567, '0'.repeat(30)]) {
      assert.equal(normalizePhone(typed), null, String(typed));
    }
  });
});
