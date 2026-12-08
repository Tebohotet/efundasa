import { test } from 'node:test';
import assert from 'node:assert/strict';
import type { CallableRequest } from 'firebase-functions/v2/https';
import { assertSignInAllowed, methodOf, policyOf, studentEmail } from './signin';
import { optEmail, optPhone, studentNumber, temporaryPassword } from './validate';

const req = (provider: string, email?: string) =>
  ({ auth: { uid: 'u', token: { firebase: { sign_in_provider: provider }, email } } }) as unknown as CallableRequest<unknown>;

test('methodOf maps providers', () => {
  assert.equal(methodOf(req('anonymous')), 'classCode');
  assert.equal(methodOf(req('password', 'a@b.co.za')), 'password');
  assert.equal(methodOf(req('password', studentEmail('S123', 'sunrise'))), 'studentNumber');
  assert.equal(methodOf(req('microsoft.com', 'a@b.com')), 'microsoft.com');
  assert.equal(methodOf(req('github.com')), 'other');
});

test('studentEmail is lower-case', () => {
  assert.equal(studentEmail('AB-12', 'Sunrise'), 'ab-12.sunrise@students.efundasa.com');
});

test('empty policy allows everything', () => {
  assert.doesNotThrow(() => assertSignInAllowed(req('github.com'), {}));
  assert.deepEqual(policyOf(undefined), { methods: [], allowedEmailDomains: [] });
});

test('methods and email domains are enforced', () => {
  const org = { settings: { auth: { methods: ['microsoft.com', 'classCode'], allowedEmailDomains: ['@Sunrise.co.za'] } } };
  assert.doesNotThrow(() => assertSignInAllowed(req('microsoft.com', 'T@sunrise.co.za'), org));
  assert.doesNotThrow(() => assertSignInAllowed(req('anonymous'), org));
  assert.throws(() => assertSignInAllowed(req('microsoft.com', 't@gmail.com'), org));
  assert.throws(() => assertSignInAllowed(req('google.com', 't@sunrise.co.za'), org));
});

test('validators', () => {
  assert.equal(optEmail(' A@B.Co.za '), 'a@b.co.za');
  assert.throws(() => optEmail('nope'));
  assert.equal(optPhone('082 123 4567'), '+27821234567');
  assert.throws(() => optPhone('123'));
  assert.equal(studentNumber(' 2026-001 '), '2026-001');
  assert.throws(() => studentNumber('a b'));
  assert.match(temporaryPassword(), /^[a-z]+-[A-Za-z0-9]{4}-[a-z]+$/);
});
