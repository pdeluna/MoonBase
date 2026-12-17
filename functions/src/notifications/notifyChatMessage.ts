import type { Firestore, Timestamp } from "firebase-admin/firestore";
import { logger } from "firebase-functions/logger";
import {
  CHAT_ANDROID_TTL_MS,
  type ChatMessage,
  type ChatMessageData,
  type ChatMessageSender,
} from "./chatMessageSender";
import { sendToDevices } from "./sendToDevices";

const FALLBACK_BASE_NAME = "MoonBase";
const FALLBACK_NICKNAME = "Someone";
const PREVIEW_MAX = 200;

// Forever mute: one constant, no parallel bool that could disagree with the timestamp.
export const CHAT_MUTE_FOREVER = new Date("9999-12-31T00:00:00.000Z");

export type ChatMuteSettings = {
  chatMutedUntil?: unknown;
} | null;

// Pure. Part 4 calls this from notifyChatMessage; Part 1 only unit-tests it.
// override: true beats an active mute (emergency / owner alert hook).
export function isChatMuted(
  settings: ChatMuteSettings,
  now: Date,
  opts: { override: boolean },
): boolean {
  if (opts.override) return false;
  const until = toDate(settings?.chatMutedUntil);
  if (until == null) return false;
  return until.getTime() > now.getTime();
}

function clipPreview(text: string): string {
  return text.length <= PREVIEW_MAX
    ? text
    : `${text.slice(0, PREVIEW_MAX)}…`;
}

function mediaCaptionLabel(photos: number, videos: number): string {
  if (videos > 0 && photos > 0) return `${videos + photos} attachments`;
  if (videos === 1) return "Video";
  if (videos > 1) return `${videos} videos`;
  if (photos === 1) return "Photo";
  return `${photos} photos`;
}

// Pure preview for the push. Game wins over text (game docs always carry text).
export function chatMessagePreview(fields: {
  text?: unknown;
  mediaPaths?: unknown;
  game?: unknown;
}): string {
  if (fields.game != null) return "Played a game";

  const trimmed =
    typeof fields.text === "string" ? fields.text.trim() : "";
  const paths = Array.isArray(fields.mediaPaths)
    ? fields.mediaPaths.filter((path): path is string => typeof path === "string")
    : [];
  const videos = paths.filter((path) => path.endsWith(".mp4"));
  const photos = paths.filter((path) => path.endsWith(".jpg"));
  const hasMedia = videos.length > 0 || photos.length > 0;

  if (trimmed.length > 0 && hasMedia) {
    return clipPreview(
      `${mediaCaptionLabel(photos.length, videos.length)} — ${trimmed}`,
    );
  }
  if (trimmed.length > 0) {
    return clipPreview(trimmed);
  }
  if (videos.length > 0 && photos.length > 0) {
    return `Sent ${videos.length + photos.length} attachments`;
  }
  if (videos.length === 1) return "Sent a video";
  if (videos.length > 1) return `Sent ${videos.length} videos`;
  if (photos.length === 1) return "Sent a photo";
  if (photos.length > 1) return `Sent ${photos.length} photos`;
  return "Sent a message";
}

// Notifies other members that a chat message was created. Edits never reach
// this function: the Cloud Function is onDocumentCreated only.
// Logs counts only: no tokens, uids, names, or message text.
export async function notifyChatMessage(
  db: Firestore,
  sender: ChatMessageSender,
  baseId: string,
  messageId: string,
): Promise<void> {
  const messageSnap = await db.doc(`bases/${baseId}/messages/${messageId}`).get();
  if (!messageSnap.exists) return;

  const authorUid = messageSnap.get("authorUid");
  const baseSnap = await db.doc(`bases/${baseId}`).get();
  if (!baseSnap.exists) return;

  const recipients = recipientUids(baseSnap.get("memberUids"), authorUid);
  if (recipients.length === 0) {
    logSummary({
      recipients: 0,
      muted: 0,
      devices: 0,
      sent: 0,
      failed: 0,
      deleted: 0,
    });
    return;
  }

  const now = new Date();
  const mentioned = mentionUidSet(messageSnap.get("mentionUids"));
  const muted = await mutedChatRecipients(db, baseId, recipients, now);
  // A mention gets through a timed mute and a forever mute. Everyone else
  // stays on the mute check.
  const audience = recipients.filter(
    (uid) => mentioned.has(uid) || !muted.has(uid),
  );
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

  const rawName = baseSnap.get("name");
  const baseName =
    typeof rawName === "string" && rawName.trim().length > 0
      ? rawName.trim()
      : FALLBACK_BASE_NAME;
  const senderName = await authorNickname(db, authorUid);
  const preview = chatMessagePreview({
    text: messageSnap.get("text"),
    mediaPaths: messageSnap.get("mediaPaths"),
    game: messageSnap.get("game"),
  });
  const sentAtMs = createdAtMs(messageSnap.get("createdAt"));

  const messages = await deviceMessages(db, audience, {
    baseId,
    messageId,
    baseName,
    senderName,
    preview,
    sentAtMs,
    mentioned,
  });
  counts.devices = messages.length;
  if (messages.length === 0) {
    logSummary(counts);
    return;
  }

  const delivery = await sendToDevices(db, sender, messages, "notifyChatMessage");
  counts.sent = delivery.sent;
  counts.failed = delivery.failed;
  counts.deleted = delivery.deleted;
  logSummary(counts);
}

function mentionUidSet(raw: unknown): Set<string> {
  const ids = new Set<string>();
  if (!Array.isArray(raw)) return ids;
  for (const uid of raw) {
    if (typeof uid === "string" && uid.length > 0) ids.add(uid);
  }
  return ids;
}

function recipientUids(memberUids: unknown, authorUid: unknown): string[] {
  if (!Array.isArray(memberUids)) return [];
  const recipients: string[] = [];
  const seen = new Set<string>();
  for (const uid of memberUids) {
    if (typeof uid !== "string" || uid.length === 0 || uid === authorUid) continue;
    if (seen.has(uid)) continue;
    seen.add(uid);
    recipients.push(uid);
  }
  return recipients;
}

// One getAll for every recipient. Missing docs are not muted. override is
// always false here — the emergency owner-alert hook stays unused.
async function mutedChatRecipients(
  db: Firestore,
  baseId: string,
  recipients: string[],
  now: Date,
): Promise<Set<string>> {
  const muted = new Set<string>();
  if (recipients.length === 0) return muted;
  const snaps = await db.getAll(
    ...recipients.map((uid) => db.doc(`bases/${baseId}/memberSettings/${uid}`)),
  );
  snaps.forEach((snap, index) => {
    const settings = snap.exists
      ? { chatMutedUntil: snap.get("chatMutedUntil") }
      : null;
    if (isChatMuted(settings, now, { override: false })) {
      muted.add(recipients[index]);
    }
  });
  return muted;
}

async function authorNickname(db: Firestore, authorUid: unknown): Promise<string> {
  if (typeof authorUid !== "string" || authorUid.length === 0) return FALLBACK_NICKNAME;
  const snap = await db.doc(`users/${authorUid}`).get();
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
    messageId: string;
    baseName: string;
    senderName: string;
    preview: string;
    sentAtMs: string;
    mentioned: Set<string>;
  },
): Promise<ChatMessage[]> {
  const messages: ChatMessage[] = [];
  for (const uid of recipients) {
    const devices = await db
      .collection(`users/${uid}/devices`)
      .where("platform", "in", ["android", "ios"])
      .get();
    for (const device of devices.docs) {
      const token = device.get("fcmToken");
      if (typeof token !== "string" || token.length === 0) continue;
      const platform = device.get("platform");
      const data: ChatMessageData = {
        type: "chat_message",
        baseId: content.baseId,
        messageId: content.messageId,
        baseName: content.baseName,
        senderName: content.senderName,
        preview: content.preview,
        recipientUid: uid,
        sentAtMs: content.sentAtMs,
      };
      const title = content.baseName;
      const body = content.mentioned.has(uid)
        ? `${content.senderName} mentioned you: ${content.preview}`
        : `${content.senderName}: ${content.preview}`;
      if (platform === "android") {
        messages.push({
          token,
          devicePath: device.ref.path,
          platform: "android",
          data,
          notification: { title, body },
          android: {
            priority: "high",
            ttl: CHAT_ANDROID_TTL_MS,
            notification: {
              channelId: "chat_messages_v1",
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
                category: "CHAT_MESSAGE",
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

function createdAtMs(createdAt: unknown): string {
  if (
    createdAt != null &&
    typeof createdAt === "object" &&
    "toMillis" in createdAt &&
    typeof (createdAt as Timestamp).toMillis === "function"
  ) {
    return String((createdAt as Timestamp).toMillis());
  }
  return "0";
}

function toDate(value: unknown): Date | null {
  if (value == null) return null;
  if (value instanceof Date) {
    return Number.isNaN(value.getTime()) ? null : value;
  }
  if (
    typeof value === "object" &&
    "toDate" in value &&
    typeof (value as { toDate: unknown }).toDate === "function"
  ) {
    const date = (value as { toDate: () => Date }).toDate();
    return Number.isNaN(date.getTime()) ? null : date;
  }
  if (typeof value === "string" || typeof value === "number") {
    const date = new Date(value);
    return Number.isNaN(date.getTime()) ? null : date;
  }
  return null;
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
    `notifyChatMessage recipients=${counts.recipients} muted=${counts.muted} devices=${counts.devices} sent=${counts.sent} failed=${counts.failed} deleted=${counts.deleted}`,
  );
}
