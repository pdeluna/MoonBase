import type { Messaging } from "firebase-admin/messaging";
import type { RingMessage } from "../calls/ringCall";
import type { DeviceSendResult, DeviceSender } from "./sendToDevices";

// Admin SDK adapter for a data-only ring. No notification block: the app draws it.
export class AdminRingSender implements DeviceSender<RingMessage> {
  constructor(private readonly messaging: Messaging) {}

  async sendEach(messages: RingMessage[]): Promise<DeviceSendResult[]> {
    const response = await this.messaging.sendEach(
      messages.map((message) => ({
        token: message.token,
        data: {
          type: message.data.type,
          baseId: message.data.baseId,
          callId: message.data.callId,
          callerName: message.data.callerName,
          baseName: message.data.baseName,
          expiresAt: message.data.expiresAt,
        },
        android: {
          priority: message.android.priority,
          ttl: message.android.ttl,
        },
      })),
    );
    return response.responses.map((item) => {
      if (item.success) return { ok: true };
      return { ok: false, code: item.error?.code ?? "" };
    });
  }
}
