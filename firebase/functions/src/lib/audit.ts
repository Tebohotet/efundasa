import { FieldValue, type Transaction } from 'firebase-admin/firestore';
import { db } from './db';

export interface AuditEntry {
  action: string;          // e.g. 'joinCode.create'
  actorUid: string;
  targetUid?: string;
  details?: Record<string, unknown>;
}

function newEntry(orgId: string, entry: AuditEntry) {
  return {
    ref: db.collection(`orgs/${orgId}/auditLog`).doc(),
    data: { ...entry, at: FieldValue.serverTimestamp() },
  };
}

/** Writes the audit entry inside a transaction (all-or-nothing with the change it records). */
export function auditInTx(tx: Transaction, orgId: string, entry: AuditEntry): void {
  const { ref, data } = newEntry(orgId, entry);
  tx.set(ref, data);
}

/** Writes the audit entry on its own. Always await it. */
export async function audit(orgId: string, entry: AuditEntry): Promise<void> {
  const { ref, data } = newEntry(orgId, entry);
  await ref.set(data);
}
