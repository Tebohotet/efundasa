# Security and POPIA notes

Not legal advice. Get a South African privacy lawyer to review consent wording, the privacy policy and the operator agreements before real learners are added.

## Principles
1. **The rules are the boundary.** The app hides things for convenience; `firestore.rules` and `storage.rules` decide what anyone can actually read or write. Every rule change comes with a test.
2. **Least privilege.** Default deny. Each role gets only what it needs.
3. **Collect less.** No ID numbers, no dates of birth, no home addresses in phase 1. Add a field only when a feature needs it, and record why in `decisions.md`.
4. **No secrets in code, chats or Git.** Use environment config / Secret Manager for server keys. Rotate any key that has ever been pasted into a chat or email.
5. **Two projects.** Experiments happen in `efundasa-dev`, never in `efundasa-prod`.
6. **Audit.** Sensitive actions (role changes, guardian links, deletions) will be written to `auditLog` by Cloud Functions in phase 2.

## Children (POPIA)
- Learners under 18 are marked `isMinor`.
- A minor's account should only be made `active` after a guardian link with `consentGiven: true` is recorded by the school. (Phase 1: the admin screen enforces this; phase 2: a Cloud Function enforces it server-side.)
- Parents only ever see their own linked children.
- The school (responsible party) decides what is collected; eFundaSA acts as operator. This needs a written operator agreement with each school.

## Before going to production
- [ ] App Check enforced on Firestore, Storage and Functions.
- [ ] Budget alerts on both projects.
- [ ] Privacy policy and terms on efundasa.com.
- [ ] Operator agreement template for schools.
- [ ] Backup: scheduled Firestore exports to a Storage bucket in `africa-south1`.
- [ ] Incident response note: who to contact, how to notify the Information Regulator and affected people.
- [ ] Password reset and email verification working.
- [ ] Penetration test / review of rules before ISO 27001 work.

## Accounts and removal (Step 3b)
- Invites match an email only when it is verified, so nobody gets a role by typing someone else's email.
- Student-number passwords are shown once and not stored by eFundaSA.
- Removing a person deletes their membership, enrolments and parent links; org-owned logins (device, class-code, student-number) are deleted from Auth. **Open question:** how long to keep a removed learner's progress, and who may ask for it to be deleted. Decide with the school and a privacy lawyer before production.
- `students.efundasa.com` must never receive mail (no MX records).

