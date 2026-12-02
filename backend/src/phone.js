// Sri Lankan phone numbers, stored one way: "+94 77 123 4567". People type them many ways.

/** The tidy form of [value], or null if it isn't a Sri Lankan number (nine digits after +94). */
export function normalizePhone(value) {
  if (typeof value !== 'string') return null;
  const text = value.trim();
  if (!/^[+0-9 ()-]+$/.test(text) || text.length > 25) return null;
  let digits = text.replace(/\D/g, '');
  if (digits.startsWith('0094')) digits = digits.slice(4);
  else if (digits.startsWith('94') && digits.length === 11) digits = digits.slice(2);
  else if (digits.startsWith('0') && digits.length === 10) digits = digits.slice(1);
  // "+94 (0) 77 ..." has a stray 0 after the country code.
  else if (text.startsWith('+') && digits.startsWith('940') && digits.length === 12) digits = digits.slice(3);
  if (!/^[1-9][0-9]{8}$/.test(digits)) return null;
  return `+94 ${digits.slice(0, 2)} ${digits.slice(2, 5)} ${digits.slice(5)}`;
}
