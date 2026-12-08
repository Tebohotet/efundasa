/**
 * Sign-in methods and each organisation's sign-in policy.
 *
 * orgs/{orgId}.settings.auth = {
 *   methods?: SignInMethod[],          // empty or missing = every method allowed
 *   allowedEmailDomains?: string[],    // e.g. ['sunrise.co.za']; empty = any domain
 * }
 */
import { HttpsError, type CallableRequest } from 'firebase-functions/v2/https';

export const SIGN_IN_METHODS = [
  'password',       // email + password
  'google.com',
  'microsoft.com',  // Microsoft 365 / Entra ID (Teams users)
  'facebook.com',
  'phone',
  'studentNumber',  // school-made account: student number + password
  'classCode',      // no login: class code or classroom device code (anonymous session)
] as const;
export type SignInMethod = (typeof SIGN_IN_METHODS)[number];

/** Student-number accounts get a made-up email that never receives mail. */
export const STUDENT_EMAIL_DOMAIN = 'students.efundasa.com';

export function studentEmail(studentNumber: string, orgSlug: string): string {
  return `${studentNumber.toLowerCase()}.${orgSlug.toLowerCase()}@${STUDENT_EMAIL_DOMAIN}`;
}

/** Which method the caller used to sign in, from their ID token. */
export function methodOf(req: CallableRequest<unknown>): SignInMethod | 'other' {
  const token = req.auth?.token;
  const provider = token?.firebase?.sign_in_provider;
  if (provider === 'anonymous') return 'classCode';
  if (provider === 'password') {
    return typeof token?.email === 'string' && token.email.endsWith(`@${STUDENT_EMAIL_DOMAIN}`)
      ? 'studentNumber'
      : 'password';
  }
  if (provider === 'google.com' || provider === 'microsoft.com' || provider === 'facebook.com' || provider === 'phone') {
    return provider;
  }
  return 'other';
}

export interface AuthPolicy {
  methods: SignInMethod[];
  allowedEmailDomains: string[];
}

export function policyOf(orgData: FirebaseFirestore.DocumentData | undefined): AuthPolicy {
  const auth = orgData?.settings?.auth ?? {};
  const methods = Array.isArray(auth.methods)
    ? auth.methods.filter((m: unknown): m is SignInMethod => SIGN_IN_METHODS.includes(m as SignInMethod))
    : [];
  const domains = Array.isArray(auth.allowedEmailDomains)
    ? auth.allowedEmailDomains.filter((d: unknown): d is string => typeof d === 'string' && d.length > 0)
        .map((d: string) => d.toLowerCase().replace(/^@/, ''))
    : [];
  return { methods, allowedEmailDomains: domains };
}

/** Throws if this organisation does not accept the way the caller signed in. */
export function assertSignInAllowed(req: CallableRequest<unknown>, orgData: FirebaseFirestore.DocumentData | undefined): void {
  const policy = policyOf(orgData);
  const method = methodOf(req);
  if (policy.methods.length > 0 && (method === 'other' || !policy.methods.includes(method))) {
    throw new HttpsError('failed-precondition',
      'This organisation does not allow this way of signing in. Use the sign-in method your organisation gave you.');
  }
  const emailMethods: SignInMethod[] = ['password', 'google.com', 'microsoft.com', 'facebook.com'];
  if (policy.allowedEmailDomains.length > 0 && method !== 'other' && emailMethods.includes(method)) {
    const email = String(req.auth?.token.email ?? '').toLowerCase();
    const domain = email.split('@')[1] ?? '';
    if (!policy.allowedEmailDomains.includes(domain)) {
      throw new HttpsError('failed-precondition',
        `This organisation only accepts accounts from: ${policy.allowedEmailDomains.join(', ')}.`);
    }
  }
}
