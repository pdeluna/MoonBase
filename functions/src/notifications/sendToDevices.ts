import type { Firestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions/logger";

// FCM's per-call cap. sendEach rejects a larger array before it sends.
const SEND_CHUNK_SIZE = 500;

// A token that will never deliver again. invalid-argument and
// mismatched-credential are not here: those codes can describe a bad payload
// or a project credential, which would match every device in the chunk.
const PERMANENTLY_DEAD_TOKEN = new Set([
  "messaging/registration-token-not-registered",
  "messaging/invalid-registration-token",
]);

export interface DeviceSendResult {
  ok: boolean;
  code?: string;
}

// The sender receives the caller's full message. This helper only needs the
// device doc path, so it can delete a permanently dead token.
export interface DeviceSender<T extends { devicePath: string }> {
  sendEach(messages: T[]): Promise<DeviceSendResult[]>;
}

export interface SendToDevicesCounts {
  sent: number;
  failed: number;
  deleted: number;
}

// Sends in chunks of 500 and deletes device docs whose tokens FCM will never
// deliver again. A delete that fails is logged and not rethrown: the messages
// were already accepted, and retrying the caller would send them again.
// logName is a counts-only label. Tokens are never logged.
export async function sendToDevices<T extends { devicePath: string }>(
  db: Firestore,
  sender: DeviceSender<T>,
  messages: T[],
  logName: string,
): Promise<SendToDevicesCounts> {
  const counts: SendToDevicesCounts = { sent: 0, failed: 0, deleted: 0 };
  for (let start = 0; start < messages.length; start += SEND_CHUNK_SIZE) {
    const chunk = messages.slice(start, start + SEND_CHUNK_SIZE);
    const results = await sender.sendEach(chunk);
    const deadPaths: string[] = [];
    for (let index = 0; index < chunk.length; index += 1) {
      const result = results[index];
      if (result?.ok) {
        counts.sent += 1;
        continue;
      }
      counts.failed += 1;
      if (result?.code != null && PERMANENTLY_DEAD_TOKEN.has(result.code)) {
        deadPaths.push(chunk[index].devicePath);
      }
    }
    if (deadPaths.length === 0) continue;
    try {
      const batch = db.batch();
      for (const path of deadPaths) {
        batch.delete(db.doc(path));
      }
      await batch.commit();
      counts.deleted += deadPaths.length;
    } catch {
      logger.error(`${logName} delete failed count=${deadPaths.length}`);
    }
  }
  return counts;
}
