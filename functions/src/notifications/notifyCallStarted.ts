import type { Firestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions/logger";
import type {
  CallAlertMessage,
  CallNotificationSender,
} from "./callNotificationSender";

// FCM's per-call cap. sendEach rejects a larger array before it sends.
const SEND_CHUNK_SIZE = 500;

// A token that will never deliver again. invalid-argument and
// mismatched-credential are not here: those codes can describe a bad payload
// or a project credential, which would match every device in the chunk.
const PERMANENTLY_DEAD_TOKEN = new Set([
  "messaging/registration-token-not-registered",
  "messaging/invalid-registration-token",
]);

const FALLBACK_NICKNAME = "Someone";

// Notifies the other members that a live call started. joinCall does not
// call this; the Firestore trigger does, so a send never blocks a join.
// Logs counts only: no tokens, uids, or nicknames.
export async function notifyCallStarted(
  db: Firestore,
  sender: CallNotificationSender,
  baseId: string,
  callId: string,
): Promise<void> {
  const callSnap = await db.doc(`bases/${baseId}/calls/${callId}`).get();
  if (!callSnap.exists || callSnap.get("status") !== "live") return;

  const baseSnap = await db.doc(`bases/${baseId}`).get();
  const baseName = baseSnap.get("name");
  if (!baseSnap.exists || typeof baseName !== "string" || baseName.trim().length === 0) {
    return;
  }

  const createdBy = callSnap.get("createdBy");
  const recipients = recipientUids(baseSnap.get("memberUids"), createdBy);
  const muted = await mutedRecipients(db, baseId, recipients);
  const audience = recipients.filter((uid) => !muted.has(uid));
  const counts = {
    recipients: recipients.length,
    muted: muted.size,
    devices: 0,
    sent: 0,
    failed: 0,
    deleted: 0,
  };
  if (audience.length === 0) {
    logSummary(counts);
    return;
  }

  const nickname = await starterNickname(db, createdBy);
  const alerts = await androidAlerts(db, audience, {
    title: baseName,
    body: `${nickname} started a call`,
    baseId,
    callId,
  });
  counts.devices = alerts.length;

  for (let start = 0; start < alerts.length; start += SEND_CHUNK_SIZE) {
    const chunk = alerts.slice(start, start + SEND_CHUNK_SIZE);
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
      // The alerts were already accepted. Rethrowing would retry the trigger
      // and send them again. The dead docs remain until a later call.
      logger.error(`notifyCallStarted delete failed count=${deadPaths.length}`);
    }
  }

  logSummary(counts);
}

function recipientUids(memberUids: unknown, createdBy: unknown): string[] {
  if (!Array.isArray(memberUids)) return [];
  const recipients: string[] = [];
  const seen = new Set<string>();
  for (const uid of memberUids) {
    if (typeof uid !== "string" || uid.length === 0 || uid === createdBy) continue;
    if (seen.has(uid)) continue;
    seen.add(uid);
    recipients.push(uid);
  }
  return recipients;
}

// One getAll for every recipient. A missing doc is not muted. Only a stored
// true mutes; any other value still receives the alert.
async function mutedRecipients(
  db: Firestore,
  baseId: string,
  recipients: string[],
): Promise<Set<string>> {
  const muted = new Set<string>();
  if (recipients.length === 0) return muted;
  const snaps = await db.getAll(
    ...recipients.map((uid) => db.doc(`bases/${baseId}/memberSettings/${uid}`)),
  );
  snaps.forEach((snap, index) => {
    if (snap.exists && snap.get("callStartedMuted") === true) {
      muted.add(recipients[index]);
    }
  });
  return muted;
}

async function starterNickname(db: Firestore, createdBy: unknown): Promise<string> {
  if (typeof createdBy !== "string" || createdBy.length === 0) return FALLBACK_NICKNAME;
  const snap = await db.doc(`users/${createdBy}`).get();
  const nickname = snap.get("nickname");
  if (typeof nickname !== "string") return FALLBACK_NICKNAME;
  const trimmed = nickname.trim();
  return trimmed.length > 0 ? trimmed : FALLBACK_NICKNAME;
}

async function androidAlerts(
  db: Firestore,
  audience: string[],
  content: {
    title: string;
    body: string;
    baseId: string;
    callId: string;
  },
): Promise<CallAlertMessage[]> {
  const alerts: CallAlertMessage[] = [];
  for (const uid of audience) {
    const devices = await db
      .collection(`users/${uid}/devices`)
      .where("platform", "==", "android")
      .get();
    for (const device of devices.docs) {
      const token = device.get("fcmToken");
      if (typeof token !== "string" || token.length === 0) continue;
      alerts.push({
        token,
        devicePath: device.ref.path,
        notification: { title: content.title, body: content.body },
        data: { type: "call_started", baseId: content.baseId, callId: content.callId },
        android: {
          priority: "high",
          ttl: 300000,
          notification: {
            channelId: "call_activity",
            tag: content.callId,
            visibility: "private",
          },
        },
      });
    }
  }
  return alerts;
}

function logSummary(counts: {
  recipients: number;
  muted: number;
  devices: number;
  sent: number;
  failed: number;
  deleted: number;
}): void {
  logger.info(
    `notifyCallStarted recipients=${counts.recipients} muted=${counts.muted} devices=${counts.devices} sent=${counts.sent} failed=${counts.failed} deleted=${counts.deleted}`,
  );
}
