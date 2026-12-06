# iOS decisions

Parked iOS work and the trigger that un-parks it. Do not re-open a row without hitting the trigger.

| ID | Decision | Un-park when |
|---|---|---|
| I1 | **iOS chat push** stays gated: `_registers` does not include iOS, so chat APNs payloads are built on the server but no iPhone tokens are written. | Ungate checklist: APNs `.p8` in Firebase console → Xcode Push Notifications + Background Modes → Remote notifications → include iOS in `_registers` → run the iOS rows of [`notifications/CHAT_DEVICE_TEST.md`](notifications/CHAT_DEVICE_TEST.md). |
| I2 | **No chat reply bridge** in `AppDelegate` for this PR. Option A uses system-drawn notifications; quick reply is parked on `park/chat-quick-reply`. | After the trip, if native quick reply is built next to `moonbase_ring` / an iOS category without FLN. |

Related: [`notifications/CHAT_NOTIFICATIONS.md`](notifications/CHAT_NOTIFICATIONS.md).
