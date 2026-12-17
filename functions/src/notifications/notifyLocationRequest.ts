import type { Firestore, Timestamp } from "firebase-admin/firestore";
import { logger } from "firebase-functions/logger";
import {
  LOCATION_REQUEST_ANDROID_TTL_MS,
  type LocationRequestData,
  type LocationRequestMessage,
  type LocationRequestSender,
} from "./locationRequestSender";
import { sendToDevices } from "./sendToDevices";

const FALLBACK_BASE_NAME = "MoonBase";
const FALLBACK_NICKNAME = "Someone";

// True when this write sets a new requestedAt. A delete, a missing time,
// or a rewrite of the same time does not fan out.
export function locationRequestFanOut(before: unknown, after: unknown): boolean {
  const next = requestedAtMillis(after);
  if (next == null) return false;
  return requestedAtMillis(before) !== next;
}

// Notifies every current member who has a location doc, except the requester.
// A location doc whose uid is no longer in memberUids is skipped. liveUntil
// is not checked: a swiped-away Live phone still has a future deadline and
// no listener. Chat mute is not checked.
// Logs counts only: no tokens, uids, or names.
export async function notifyLocationRequest(
  db: Firestore,
  sender: LocationRequestSender,
  baseId: string,
  requesterUid: string,
  beforeRequestedAt: unknown,
  afterRequestedAt: unknown,
): Promise<void> {
  if (!locationRequestFanOut(beforeRequestedAt, afterRequestedAt)) return;

  const baseSnap = await db.doc(`bases/${baseId}`).get();
  if (!baseSnap.exists) return;
  const rawName = baseSnap.get("name");
  const baseName =
    typeof rawName === "string" && rawName.trim().length > 0
      ? rawName.trim()
      : FALLBACK_BASE_NAME;

  const members = memberUidSet(baseSnap.get("memberUids"));
  const locations = await db.collection(`bases/${baseId}/locations`).get();
  const recipients: string[] = [];
  const seen = new Set<string>();
  for (const doc of locations.docs) {
    if (doc.id.length === 0 || doc.id === requesterUid || seen.has(doc.id)) continue;
    if (!members.has(doc.id)) continue;
    seen.add(doc.id);
    recipients.push(doc.id);
  }
  const counts = { recipients: recipients.length, devices: 0, sent: 0, failed: 0, deleted: 0 };
  if (recipients.length === 0) {
    logSummary(counts);
    return;
  }

  const senderName = await requesterNickname(db, requesterUid);
  const sentAtMs = String(requestedAtMillis(afterRequestedAt) ?? 0);
  const messages = await deviceMessages(db, recipients, {
    baseId,
    baseName,
    senderName,
    sentAtMs,
  });
  counts.devices = messages.length;
  if (messages.length === 0) {
    logSummary(counts);
    return;
  }
  const delivery = await sendToDevices(db, sender, messages, "notifyLocationRequest");
  counts.sent = delivery.sent;
  counts.failed = delivery.failed;
  counts.deleted = delivery.deleted;
  logSummary(counts);
}

function memberUidSet(raw: unknown): Set<string> {
  const ids = new Set<string>();
  if (!Array.isArray(raw)) return ids;
  for (const uid of raw) {
    if (typeof uid === "string" && uid.length > 0) ids.add(uid);
  }
  return ids;
}

function requestedAtMillis(value: unknown): number | null {
  if (value == null) return null;
  if (value instanceof Date) {
    return Number.isNaN(value.getTime()) ? null : value.getTime();
  }
  if (
    typeof value === "object" &&
    "toMillis" in value &&
    typeof (value as Timestamp).toMillis === "function"
  ) {
    const ms = (value as Timestamp).toMillis();
    return typeof ms === "number" && !Number.isNaN(ms) ? ms : null;
  }
  return null;
}

async function requesterNickname(db: Firestore, uid: string): Promise<string> {
  if (uid.length === 0) return FALLBACK_NICKNAME;
  const snap = await db.doc(`users/${uid}`).get();
  const nickname = snap.get("nickname");
  if (typeof nickname !== "string") return FALLBACK_NICKNAME;
  const trimmed = nickname.trim();
  return trimmed.length > 0 ? trimmed : FALLBACK_NICKNAME;
}

async function deviceMessages(
  db: Firestore,
  recipients: string[],
  content: {
    baseId: string;
    baseName: string;
    senderName: string;
    sentAtMs: string;
  },
): Promise<LocationRequestMessage[]> {
  const messages: LocationRequestMessage[] = [];
  const title = content.baseName;
  const body = `${content.senderName} asked where everyone is. Tap to update.`;
  for (const uid of recipients) {
    const devices = await db
      .collection(`users/${uid}/devices`)
      .where("platform", "in", ["android", "ios"])
      .get();
    for (const device of devices.docs) {
      const token = device.get("fcmToken");
      if (typeof token !== "string" || token.length === 0) continue;
      const platform = device.get("platform");
      const data: LocationRequestData = {
        type: "location_request",
        baseId: content.baseId,
        baseName: content.baseName,
        senderName: content.senderName,
        recipientUid: uid,
        sentAtMs: content.sentAtMs,
      };
      if (platform === "android") {
        messages.push({
          token,
          devicePath: device.ref.path,
          platform: "android",
          data,
          notification: { title, body },
          android: {
            priority: "high",
            ttl: LOCATION_REQUEST_ANDROID_TTL_MS,
            notification: {
              channelId: "location_requests_v1",
              tag: content.baseId,
              visibility: "private",
            },
          },
        });
        continue;
      }
      if (platform === "ios") {
        messages.push({
          token,
          devicePath: device.ref.path,
          platform: "ios",
          data,
          notification: { title, body },
          apns: {
            headers: {
              "apns-push-type": "alert",
              "apns-priority": "10",
            },
            payload: {
              aps: {
                alert: { title, body },
                sound: "default",
                category: "LOCATION_REQUEST",
                "thread-id": content.baseId,
              },
            },
          },
        });
      }
    }
  }
  return messages;
}

function logSummary(counts: {
  recipients: number;
  devices: number;
  sent: number;
  failed: number;
  deleted: number;
}): void {
  logger.info(
    `notifyLocationRequest recipients=${counts.recipients} devices=${counts.devices} sent=${counts.sent} failed=${counts.failed} deleted=${counts.deleted}`,
  );
}
