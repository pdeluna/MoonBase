import type { DocumentSnapshot, Firestore } from "firebase-admin/firestore";

// A missing doc, a missing field, or a blank value is not a token.
export function readFcmToken(snap: DocumentSnapshot): string | null {
  if (!snap.exists) return null;
  const value = snap.get("fcmToken");
  return typeof value === "string" && value.length > 0 ? value : null;
}

// Deletes every other device doc that holds afterToken. A reinstall writes a
// new device id and leaves the previous doc behind, so another doc for the
// same user is removed too. This doc stays. A delete, or a write whose token
// did not change, does not query.
export async function dedupeDeviceToken(
  db: Firestore,
  docPath: string,
  beforeToken: string | null,
  afterToken: string | null,
): Promise<void> {
  if (afterToken == null || afterToken === beforeToken) return;
  const found = await db
    .collectionGroup("devices")
    .where("fcmToken", "==", afterToken)
    .get();
  const stale = found.docs.filter((doc) => doc.ref.path !== docPath);
  if (stale.length === 0) return;
  const batch = db.batch();
  for (const doc of stale) {
    batch.delete(doc.ref);
  }
  await batch.commit();
}
