// Creates a REAL organisation (school, church, business) and its owner, in a real Firebase project.
// Use it once per new organisation. It never touches demo data and refuses to run against the emulators.
//
// 1. Download a service-account key for the project: Firebase console → Project settings →
//    Service accounts → Generate new private key. Save it OUTSIDE the repo, e.g.
//    C:\eFundaSA\keys\efundasa-prod.json  (anyone with this file has full access: keep it safe).
// 2. Git Bash, from firebase/tests:
//      export GOOGLE_APPLICATION_CREDENTIALS=/c/eFundaSA/keys/efundasa-prod.json
//      npm run create-org -- --project efundasa-prod --org pilot-school --name "Pilot School" \
//        --slug pilotschool --type school --owner-email you@example.com --owner-name "Teboho Teisi"
//
// The owner signs in with that email. If the account does not exist yet, it is created with a
// temporary password that is printed ONCE; change it after the first sign-in ("Forgot password").
import { randomBytes } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';

function args() {
  const out = {};
  const a = process.argv.slice(2);
  for (let i = 0; i < a.length; i += 2) {
    if (!a[i].startsWith('--')) throw new Error(`Unexpected argument: ${a[i]}`);
    out[a[i].slice(2)] = a[i + 1];
  }
  return out;
}

const o = args();
const required = ['project', 'org', 'name', 'slug', 'type', 'owner-email'];
const missing = required.filter((k) => !o[k]);
if (missing.length) {
  console.error(`Missing: ${missing.map((k) => `--${k}`).join(' ')}\nSee the top of admin-create-org.js for an example.`);
  process.exit(1);
}

// Safety checks.
if (process.env.FIRESTORE_EMULATOR_HOST || process.env.FIREBASE_AUTH_EMULATOR_HOST) {
  throw new Error('Emulator variables are set; this script is for real projects. Close this terminal and open a new one.');
}
if (o.project.startsWith('demo-')) throw new Error('Use npm run seed for demo projects.');
const keyFile = process.env.GOOGLE_APPLICATION_CREDENTIALS;
if (!keyFile) throw new Error('Set GOOGLE_APPLICATION_CREDENTIALS to the service-account key file (see the top of this file).');
const keyProject = JSON.parse(readFileSync(keyFile, 'utf8')).project_id;
if (keyProject !== o.project) throw new Error(`The key file is for "${keyProject}", not "${o.project}".`);
if (!/^[a-z0-9-]{2,40}$/.test(o.org)) throw new Error('--org: 2-40 lower-case letters, numbers or dashes.');
if (!/^[a-z0-9-]{2,40}$/.test(o.slug)) throw new Error('--slug (school code): 2-40 lower-case letters, numbers or dashes.');
if (!['school', 'church', 'business', 'tutor', 'ngo'].includes(o.type)) {
  throw new Error('--type: school, church, business, tutor or ngo.');
}

initializeApp({ credential: applicationDefault(), projectId: o.project });
const auth = getAuth();
const db = getFirestore();
const now = FieldValue.serverTimestamp();

const orgRef = db.doc(`orgs/${o.org}`);
if ((await orgRef.get()).exists) throw new Error(`Organisation "${o.org}" already exists in ${o.project}. Nothing changed.`);
const slugTaken = await db.collection('orgs').where('slug', '==', o.slug).limit(1).get();
if (!slugTaken.empty) throw new Error(`School code "${o.slug}" is already used by "${slugTaken.docs[0].id}". Nothing changed.`);

const email = o['owner-email'].trim().toLowerCase();
const ownerName = o['owner-name'] ?? email.split('@')[0];
let owner;
let tempPassword;
try {
  owner = await auth.getUserByEmail(email);
} catch {
  tempPassword = `${randomBytes(9).toString('base64url')}-Ef1`;
  owner = await auth.createUser({ email, password: tempPassword, displayName: ownerName });
}

const batch = db.batch();
batch.set(orgRef, {
  name: o.name, slug: o.slug, type: o.type, status: 'active', ownerUid: owner.uid,
  createdAt: now, updatedAt: now,
});
batch.set(db.doc(`orgs/${o.org}/members/${owner.uid}`), {
  uid: owner.uid, role: 'owner', status: 'active', displayName: ownerName, isMinor: false,
  accountType: 'full', joinedVia: 'setup', joinedAt: now, updatedAt: now,
});
batch.set(db.doc(`orgs/${o.org}/auditLog/${Date.now()}-setup`), {
  action: 'org.create', actorUid: 'setup-script', targetUid: owner.uid, details: { slug: o.slug, type: o.type }, at: now,
});
await batch.commit();

console.log(`\nCreated "${o.name}" (${o.org}) in ${o.project}. School code: ${o.slug}`);
console.log(`Owner: ${email} (${owner.uid})`);
if (tempPassword) {
  console.log(`Temporary password (shown once): ${tempPassword}`);
  console.log('Sign in, then use "Forgot password" to set your own.');
} else {
  console.log('The owner already had an account: sign in as usual.');
}
