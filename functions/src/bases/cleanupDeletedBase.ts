import type { Firestore } from "firebase-admin/firestore";

// Deletes files under one prefix. The prefix always ends in `/`.
export interface StoragePrefixDeleter {
  deleteFiles(query: { prefix: string }): Promise<unknown>;
}

// `bases/abc/` does not match `bases/abcd/...`. Built only from the base id,
// never from document fields.
export function storagePrefixForDeletedBase(baseId: string): string {
  if (baseId.length === 0 || baseId.includes("/")) {
    throw new Error("cleanupDeletedBase requires a single base id");
  }
  return `bases/${baseId}/`;
}

// Leftovers the client delete does not remove: descendants of the base
// (messages, locations, location requests, member settings, reactions,
// calls, locks), invite
// codes that still point at it, and Storage under that base. Safe to run
// again after a partial run.
export async function cleanupDeletedBaseData(args: {
  db: Firestore;
  bucket: StoragePrefixDeleter;
  baseId: string;
}): Promise<void> {
  const prefix = storagePrefixForDeletedBase(args.baseId);
  await args.db.recursiveDelete(args.db.doc(`bases/${args.baseId}`));
  await deleteInviteCodes(args.db, args.baseId);
  await args.bucket.deleteFiles({ prefix });
}

async function deleteInviteCodes(db: Firestore, baseId: string): Promise<void> {
  const pageSize = 400;
  while (true) {
    const page = await db
      .collection("inviteCodes")
      .where("baseId", "==", baseId)
      .limit(pageSize)
      .get();
    if (page.empty) return;
    const batch = db.batch();
    for (const doc of page.docs) {
      batch.delete(doc.ref);
    }
    await batch.commit();
    if (page.size < pageSize) return;
  }
}
