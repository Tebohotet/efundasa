import { randomInt } from 'node:crypto';
import { HttpsError } from 'firebase-functions/v2/https';

/** Lower-cased email, or undefined when empty. Throws on an obviously invalid address. */
export function optEmail(v: unknown): string | undefined {
  if (v === undefined || v === null || v === '') return undefined;
  if (typeof v !== 'string') throw new HttpsError('invalid-argument', 'email must be text.');
  const e = v.trim().toLowerCase();
  if (e.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e)) {
    throw new HttpsError('invalid-argument', 'That email address does not look right.');
  }
  return e;
}

/**
 * Phone in E.164 form (+27821234567). South African local numbers (0821234567) become +27...
 * Undefined when empty.
 */
export function optPhone(v: unknown): string | undefined {
  if (v === undefined || v === null || v === '') return undefined;
  if (typeof v !== 'string') throw new HttpsError('invalid-argument', 'phone must be text.');
  let p = v.replace(/[\s()-]/g, '');
  if (/^0\d{9}$/.test(p)) p = `+27${p.slice(1)}`;
  if (!/^\+[1-9]\d{7,14}$/.test(p)) {
    throw new HttpsError('invalid-argument', 'That phone number does not look right. Use 082 123 4567 or +27 82 123 4567.');
  }
  return p;
}

export function bool(v: unknown, field: string, fallback: boolean): boolean {
  if (v === undefined || v === null) return fallback;
  if (typeof v !== 'boolean') throw new HttpsError('invalid-argument', `${field} must be true or false.`);
  return v;
}

/** Student numbers: letters, digits and dashes, 1–30 characters. */
export function studentNumber(v: unknown): string {
  if (typeof v !== 'string' || !/^[A-Za-z0-9-]{1,30}$/.test(v.trim())) {
    throw new HttpsError('invalid-argument', 'Student number may only have letters, numbers and dashes (max 30).');
  }
  return v.trim();
}

/** A readable temporary password, e.g. "kite-7Q4m-river". */
export function temporaryPassword(): string {
  const words = ['river', 'kite', 'lion', 'maple', 'cloud', 'drum', 'rain', 'stone', 'baobab', 'zebra', 'sun', 'leaf'];
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789';
  const mid = Array.from({ length: 4 }, () => alphabet[randomInt(alphabet.length)]).join('');
  return `${words[randomInt(words.length)]}-${mid}-${words[randomInt(words.length)]}`;
}
