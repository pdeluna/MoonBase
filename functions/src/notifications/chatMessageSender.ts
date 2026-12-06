import type { Messaging } from "firebase-admin/messaging";
import type { DeviceSendResult, DeviceSender } from "./sendToDevices";

export const CHAT_ANDROID_TTL_MS = 24 * 60 * 60 * 1000;

// All data values are strings. devicePath is for dead-token cleanup only.
export interface ChatMessageData {
  type: "chat_message";
  baseId: string;
  messageId: string;
  baseName: string;
  senderName: string;
  preview: string;
  recipientUid: string;
  sentAtMs: string;
}

export interface AndroidChatMessage {
  token: string;
  devicePath: string;
  platform: "android";
  data: ChatMessageData;
  notification: {
    title: string;
    body: string;
  };
  android: {
    priority: "high";
    ttl: typeof CHAT_ANDROID_TTL_MS;
    notification: {
      channelId: "chat_messages_v1";
      tag: string;
      visibility: "private";
    };
  };
}

export interface IosChatMessage {
  token: string;
  devicePath: string;
  platform: "ios";
  data: ChatMessageData;
  notification: {
    title: string;
    body: string;
  };
  apns: {
    headers: {
      "apns-push-type": "alert";
      "apns-priority": "10";
    };
    payload: {
      aps: {
        alert: {
          title: string;
          body: string;
        };
        sound: "default";
        category: "CHAT_MESSAGE";
        "thread-id": string;
      };
    };
  };
}

export type ChatMessage = AndroidChatMessage | IosChatMessage;

export type ChatMessageSender = DeviceSender<ChatMessage>;

// Admin SDK adapter. Does not log, so a token in a message cannot reach a log.
export class AdminChatMessageSender implements ChatMessageSender {
  constructor(private readonly messaging: Messaging) {}

  async sendEach(messages: ChatMessage[]): Promise<DeviceSendResult[]> {
    const response = await this.messaging.sendEach(
      messages.map((message) => {
        const data = {
          type: message.data.type,
          baseId: message.data.baseId,
          messageId: message.data.messageId,
          baseName: message.data.baseName,
          senderName: message.data.senderName,
          preview: message.data.preview,
          recipientUid: message.data.recipientUid,
          sentAtMs: message.data.sentAtMs,
        };
        if (message.platform === "android") {
          return {
            token: message.token,
            notification: {
              title: message.notification.title,
              body: message.notification.body,
            },
            data,
            android: {
              priority: message.android.priority,
              ttl: message.android.ttl,
              notification: {
                channelId: message.android.notification.channelId,
                tag: message.android.notification.tag,
                visibility: message.android.notification.visibility,
              },
            },
          };
        }
        return {
          token: message.token,
          notification: {
            title: message.notification.title,
            body: message.notification.body,
          },
          data,
          apns: {
            headers: {
              "apns-push-type": message.apns.headers["apns-push-type"],
              "apns-priority": message.apns.headers["apns-priority"],
            },
            payload: {
              aps: {
                alert: {
                  title: message.apns.payload.aps.alert.title,
                  body: message.apns.payload.aps.alert.body,
                },
                sound: message.apns.payload.aps.sound,
                category: message.apns.payload.aps.category,
                "thread-id": message.apns.payload.aps["thread-id"],
              },
            },
          },
        };
      }),
    );
    return response.responses.map((item) => {
      if (item.success) return { ok: true };
      return { ok: false, code: item.error?.code ?? "" };
    });
  }
}
