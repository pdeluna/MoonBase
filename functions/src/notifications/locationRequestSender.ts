import type { Messaging } from "firebase-admin/messaging";
import type { DeviceSendResult, DeviceSender } from "./sendToDevices";

export const LOCATION_REQUEST_ANDROID_TTL_MS = 24 * 60 * 60 * 1000;

// All data values are strings. devicePath is for dead-token cleanup only.
export interface LocationRequestData {
  type: "location_request";
  baseId: string;
  baseName: string;
  senderName: string;
  recipientUid: string;
  sentAtMs: string;
}

export interface AndroidLocationRequest {
  token: string;
  devicePath: string;
  platform: "android";
  data: LocationRequestData;
  notification: { title: string; body: string };
  android: {
    priority: "high";
    ttl: typeof LOCATION_REQUEST_ANDROID_TTL_MS;
    notification: {
      channelId: "location_requests_v1";
      tag: string;
      visibility: "private";
    };
  };
}

export interface IosLocationRequest {
  token: string;
  devicePath: string;
  platform: "ios";
  data: LocationRequestData;
  notification: { title: string; body: string };
  apns: {
    headers: {
      "apns-push-type": "alert";
      "apns-priority": "10";
    };
    payload: {
      aps: {
        alert: { title: string; body: string };
        sound: "default";
        category: "LOCATION_REQUEST";
        "thread-id": string;
      };
    };
  };
}

export type LocationRequestMessage = AndroidLocationRequest | IosLocationRequest;

export type LocationRequestSender = DeviceSender<LocationRequestMessage>;

export class AdminLocationRequestSender implements LocationRequestSender {
  constructor(private readonly messaging: Messaging) {}

  async sendEach(messages: LocationRequestMessage[]): Promise<DeviceSendResult[]> {
    const response = await this.messaging.sendEach(
      messages.map((message) => {
        const data = {
          type: message.data.type,
          baseId: message.data.baseId,
          baseName: message.data.baseName,
          senderName: message.data.senderName,
          recipientUid: message.data.recipientUid,
          sentAtMs: message.data.sentAtMs,
        };
        if (message.platform === "android") {
          return {
            token: message.token,
            notification: message.notification,
            data,
            android: {
              priority: message.android.priority,
              ttl: message.android.ttl,
              notification: message.android.notification,
            },
          };
        }
        return {
          token: message.token,
          notification: message.notification,
          data,
          apns: message.apns,
        };
      }),
    );
    return response.responses.map((item) => {
      if (item.success) return { ok: true };
      return { ok: false, code: item.error?.code ?? "" };
    });
  }
}
