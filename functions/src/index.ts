import { initializeApp, getApps } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { getStorage } from "firebase-admin/storage";
import { onDocumentCreated, onDocumentDeleted, onDocumentUpdated, onDocumentWritten } from "firebase-functions/v2/firestore";
import { HttpsError, onCall, onRequest } from "firebase-functions/v2/https";
import { RoomServiceClient } from "livekit-server-sdk";
import { livekitApiKey, livekitApiSecret, livekitUrl } from "./config/secrets";
import {
  CallError,
  joinCall as performJoinCall,
  TOKEN_TTL_SECONDS,
} from "./calls/joinCall";
import { handleLivekitWebhook } from "./calls/livekitWebhook";
import { onRingStatusChanged as sendRingCancel } from "./calls/onRingStatusChanged";
import { LivekitRoomGateway } from "./calls/roomGateway";
import { ringCall as performRingCall } from "./calls/ringCall";
import { AdminCallNotificationSender } from "./notifications/callNotificationSender";
import { AdminChatMessageSender } from "./notifications/chatMessageSender";
import { AdminRingCancelSender, AdminRingSender } from "./notifications/ringSender";
import {
  dedupeDeviceToken as dedupeStoredTokens,
  readFcmToken,
} from "./notifications/dedupeDeviceToken";
import { notifyCallStarted as sendCallStartedNotifications } from "./notifications/notifyCallStarted";
import { notifyChatMessage as sendChatMessageNotifications } from "./notifications/notifyChatMessage";
import { notifyLocationRequest as sendLocationRequestNotifications } from "./notifications/notifyLocationRequest";
import { AdminLocationRequestSender } from "./notifications/locationRequestSender";
import {
  ChatMuteError,
  setChatMute as performSetChatMute,
} from "./notifications/setChatMute";
import {
  ChatGameError,
  playChatGame as performPlayChatGame,
} from "./chatGames/playChatGame";
import { cleanupDeletedBaseData } from "./bases/cleanupDeletedBase";

if (getApps().length === 0) {
  initializeApp();
}

const region = "us-central1";

export const joinCall = onCall(
  {
    region,
    invoker: "public",
    secrets: [livekitUrl, livekitApiKey, livekitApiSecret],
  },
  async (request) => {
    const url = livekitUrl.value();
    const apiKey = livekitApiKey.value();
    const apiSecret = livekitApiSecret.value();
    try {
      return await performJoinCall({
        db: getFirestore(),
        rooms: new LivekitRoomGateway(new RoomServiceClient(url, apiKey, apiSecret)),
        tokens: {
          apiKey,
          apiSecret,
          url,
          ttlSeconds: TOKEN_TTL_SECONDS,
        },
        uid: request.auth?.uid ?? null,
        input: request.data,
      });
    } catch (err) {
      if (err instanceof CallError) {
        throw new HttpsError(err.code, err.message);
      }
      throw err;
    }
  },
);

export const ringCall = onCall(
  {
    region,
    invoker: "public",
    secrets: [livekitUrl, livekitApiKey, livekitApiSecret],
  },
  async (request) => {
    const url = livekitUrl.value();
    const apiKey = livekitApiKey.value();
    const apiSecret = livekitApiSecret.value();
    try {
      return await performRingCall({
        db: getFirestore(),
        rooms: new LivekitRoomGateway(new RoomServiceClient(url, apiKey, apiSecret)),
        sender: new AdminRingSender(getMessaging()),
        uid: request.auth?.uid ?? null,
        input: request.data,
      });
    } catch (err) {
      if (err instanceof CallError) {
        throw new HttpsError(err.code, err.message);
      }
      throw err;
    }
  },
);

export const playChatGame = onCall(
  { region, invoker: "public" },
  async (request) => {
    try {
      return await performPlayChatGame({
        db: getFirestore(),
        uid: request.auth?.uid ?? null,
        input: request.data,
      });
    } catch (err) {
      if (err instanceof ChatGameError) {
        throw new HttpsError(err.code, err.message);
      }
      throw err;
    }
  },
);

export const setChatMute = onCall(
  { region, invoker: "public" },
  async (request) => {
    try {
      return await performSetChatMute({
        db: getFirestore(),
        uid: request.auth?.uid ?? null,
        input: request.data,
      });
    } catch (err) {
      if (err instanceof ChatMuteError) {
        throw new HttpsError(err.code, err.message);
      }
      throw err;
    }
  },
);

export const livekitWebhook = onRequest(
  {
    region,
    invoker: "public",
    secrets: [livekitUrl, livekitApiKey, livekitApiSecret],
  },
  async (req, res) => {
    const url = livekitUrl.value();
    const apiKey = livekitApiKey.value();
    const apiSecret = livekitApiSecret.value();
    const rawBody = req.rawBody ? req.rawBody.toString("utf8") : "";
    const result = await handleLivekitWebhook({
      db: getFirestore(),
      rooms: new LivekitRoomGateway(new RoomServiceClient(url, apiKey, apiSecret)),
      apiKey,
      apiSecret,
      method: req.method,
      rawBody,
      authorization: req.get("Authorization") ?? undefined,
    });
    res.status(result.status).end();
  },
);

export const dedupeDeviceToken = onDocumentWritten(
  {
    document: "users/{uid}/devices/{deviceId}",
    region,
  },
  async (event) => {
    const change = event.data;
    if (!change) return;
    const { uid, deviceId } = event.params;
    await dedupeStoredTokens(
      getFirestore(),
      `users/${uid}/devices/${deviceId}`,
      readFcmToken(change.before),
      readFcmToken(change.after),
    );
  },
);

// Private (default auth): invoker is omitted. joinCall does not send this.
export const onRingStatusChanged = onDocumentUpdated(
  {
    document: "bases/{baseId}/calls/{callId}/rings/{uid}",
    region,
  },
  async (event) => {
    const change = event.data;
    if (!change) return;
    const { baseId, callId, uid } = event.params;
    await sendRingCancel(
      getFirestore(),
      new AdminRingCancelSender(getMessaging()),
      baseId,
      callId,
      uid,
      change.before.get("status"),
      change.after.get("status"),
      change.before.get("expiresAt"),
      change.after.get("endedReason"),
    );
  },
);

// Private (default auth): invoker is omitted. joinCall does not wait for this.
export const notifyCallStarted = onDocumentCreated(
  {
    document: "bases/{baseId}/calls/{callId}",
    region,
  },
  async (event) => {
    const { baseId, callId } = event.params;
    await sendCallStartedNotifications(
      getFirestore(),
      new AdminCallNotificationSender(getMessaging()),
      baseId,
      callId,
    );
  },
);

// Private (default auth). The client already removed invites, events,
// settings, members, and the base doc. This sweep is the rest.
export const cleanupDeletedBase = onDocumentDeleted(
  {
    document: "bases/{baseId}",
    region,
  },
  async (event) => {
    await cleanupDeletedBaseData({
      db: getFirestore(),
      bucket: getStorage().bucket(),
      baseId: event.params.baseId,
    });
  },
);

// Private (default auth). Create and the cooldown update both fan out.
// A rewrite of the same requestedAt does not.
export const notifyLocationRequest = onDocumentWritten(
  {
    document: "bases/{baseId}/locationRequests/{uid}",
    region,
  },
  async (event) => {
    const change = event.data;
    if (!change) return;
    const { baseId, uid } = event.params;
    await sendLocationRequestNotifications(
      getFirestore(),
      new AdminLocationRequestSender(getMessaging()),
      baseId,
      uid,
      change.before.exists ? change.before.get("requestedAt") : undefined,
      change.after.exists ? change.after.get("requestedAt") : undefined,
    );
  },
);

// Private (default auth): invoker is omitted. Create only — edits never notify.
export const notifyChatMessage = onDocumentCreated(
  {
    document: "bases/{baseId}/messages/{messageId}",
    region,
  },
  async (event) => {
    const { baseId, messageId } = event.params;
    await sendChatMessageNotifications(
      getFirestore(),
      new AdminChatMessageSender(getMessaging()),
      baseId,
      messageId,
    );
  },
);
