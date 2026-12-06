import assert from 'node:assert/strict';
import { test } from 'node:test';
import { CODE_ALPHABET, CODE_LENGTH, formatCode, generateCode, normalizeCode } from './codes';

test('generated codes use only the safe alphabet', () => {
  for (let i = 0; i < 1000; i++) {
    const c = generateCode();
    assert.equal(c.length, CODE_LENGTH);
    for (const ch of c) assert.ok(CODE_ALPHABET.includes(ch), `bad char ${ch}`);
  }
});

test('alphabet has no look-alikes', () => {
  for (const ch of 'O0I1') assert.ok(!CODE_ALPHABET.includes(ch));
});

test('codes are not repeated in a large sample', () => {
  const seen = new Set<string>();
  for (let i = 0; i < 10000; i++) seen.add(generateCode());
  assert.equal(seen.size, 10000);
});

test('normalize accepts dashes, spaces and lower case', () => {
  assert.equal(normalizeCode('math-kzn7'), 'MATHKZN7');
  assert.equal(normalizeCode(' MATH KZN7 '), 'MATHKZN7');
});

test('normalize rejects wrong length, look-alikes and non-strings', () => {
  assert.equal(normalizeCode('MATH-KZN'), null);
  assert.equal(normalizeCode('MATH-KZN77'), null);
  assert.equal(normalizeCode('MATH-K0N7'), null);
  assert.equal(normalizeCode('MATH-KIN7'), null);
  assert.equal(normalizeCode(12345678), null);
  assert.equal(normalizeCode(undefined), null);
});

test('format adds the dash', () => {
  assert.equal(formatCode('MATHKZN7'), 'MATH-KZN7');
});
