/**
 * eFundaSA Cloud Functions. One folder per feature; export each function here.
 * Add-ons (invites, managed learner accounts, WhatsApp, payments, Teams) follow the same pattern:
 *   src/<feature>/<feature>.ts  +  an export line below  +  tests in firebase/tests.
 */
import './config';

export { createJoinCode, joinWithCode, revokeJoinCode } from './joinCodes/joinCodes';
export { acceptInvite, acceptMyInvites, createInvite, revokeInvite } from './invites/invites';
export { createManagedLearner, resetManagedPassword } from './accounts/managed';
export { removeMember } from './members/removeMember';
export { linkGuardian, setEnrollments, unlinkGuardian, updateMember } from './people/people';
export { onLessonWritten } from './content/outline';
