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
export { onProgressWritten } from './engagement/engagement';

// efunda_chat: chats about a learner or a course, class groups, the helpdesk, reports and the legal page.
// The school's own rules (strict: most learners are children) are in chat/chat.ts; the chat itself is the
// shared package.
import { chatFunctions } from 'efunda_chat_functions';
import { chatOptions } from './chat/chat';
export const {
  chatStart, chatCreateGroup, chatManageMembers, chatSend,
  chatReport, chatListReports, chatModerate, chatResolveReport, chatRetention,
  chatLegalMe, chatLegalRequest, chatLegalHold, chatLegalDecide, chatLegalDownload, chatLegalVerify, chatLegalList,
  chatAuditList, chatExportMyData,
  chatSupportMe, chatSupportOpen, chatSupportList, chatSupportAgents, chatSupportAction, chatSupportRate, chatSupportReplies,
} = chatFunctions(chatOptions);
