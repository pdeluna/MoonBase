import type { Messaging } from "firebase-admin/messaging";

// One Android "started a call" alert. devicePath is the device doc to delete
// when FCM says the token is permanently dead. It is not part of the payload.
export interface CallAlertMessage {
  token: string;
  devicePath: string;
  notification: {
    title: string;
    body: string;
  };
  data: {
    type: "call_started";
    baseId: string;
    callId: string;
  };
  android: {
    priority: "high";
    ttl: 300000;
    notification: {
      channelId: "call_activity";
      tag: string;
      visibility: "private";
    };
  };
}

export interface CallAlertSendResult {
  ok: boolean;
  code?: string;
}

// sendEach, one chunk at a time. The caller never passes an empty chunk.
export interface CallNotificationSender {
  sendEach(messages: CallAlertMessage[]): Promise<CallAlertSendResult[]>;
}

// Admin SDK adapter. Does not log, so a token in a message cannot reach a log.
export class AdminCallNotificationSender implements CallNotificationSender {
  constructor(private readonly messaging: Messaging) {}

  async sendEach(messages: CallAlertMessage[]): Promise<CallAlertSendResult[]> {
    const response = await this.messaging.sendEach(
      messages.map((message) => ({
        token: message.token,
        notification: {
          title: message.notification.title,
          body: message.notification.body,
        },
        data: {
          type: message.data.type,
          baseId: message.data.baseId,
          callId: message.data.callId,
        },
        android: {
          priority: message.android.priority,
          ttl: message.android.ttl,
          notification: {
            channelId: message.android.notification.channelId,
            tag: message.android.notification.tag,
            visibility: message.android.notification.visibility,
          },
        },
      })),
    );
    return response.responses.map((item) => {
      if (item.success) return { ok: true };
      return { ok: false, code: item.error?.code ?? "" };
    });
  }
}
