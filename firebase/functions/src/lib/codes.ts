import { randomInt } from 'node:crypto';

/**
 * Class codes: 8 characters shown as XXXX-XXXX.
 * No 0/O or 1/I, so codes read well on a board, a printout or a phone.
 * 32^8 ≈ 1.1 trillion combinations; codes also expire and have a use limit.
 */
export const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
export const CODE_LENGTH = 8;

/** Cryptographically random code, stored without the dash. */
export function generateCode(): string {
  let out = '';
  for (let i = 0; i < CODE_LENGTH; i++) out += CODE_ALPHABET[randomInt(CODE_ALPHABET.length)];
  return out;
}

/**
 * Turns what a person typed into the stored form: upper case, spaces and dashes removed.
 * Returns null when the result cannot be a code (wrong length, or O/0/I/1, which codes never use).
 * We do not guess what a mistyped character "meant": a guess could join the wrong class.
 */
export function normalizeCode(input: unknown): string | null {
  if (typeof input !== 'string') return null;
  const cleaned = input.toUpperCase().replace(/[\s-]/g, '');
  if (cleaned.length !== CODE_LENGTH) return null;
  for (const ch of cleaned) if (!CODE_ALPHABET.includes(ch)) return null;
  return cleaned;
}

/** "ABCDEFGH" -> "ABCD-EFGH" */
export function formatCode(code: string): string {
  return `${code.slice(0, 4)}-${code.slice(4)}`;
}
