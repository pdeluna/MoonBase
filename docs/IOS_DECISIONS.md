# iOS decisions

Parked iOS work and the trigger that un-parks it. Do not re-open a row without hitting the trigger.

| ID | Decision | Un-park when |
|---|---|---|
| I1 | **iOS chat push ungated** (Dec 7, 2026): iPhones register for chat pushes (`_registers` includes iOS), with an APNs token wait before `getToken`, an iOS permission ask, a `Runner.entitlements` with `aps-environment`, and the `remote-notification` background mode. Calls and rings stay Android-only on the server. Opening a chat doesn't clear Notification Center on iOS yet. | iOS ringing (CallKit/PushKit) and clear-on-open for iOS after the trip. | | Ungate checklist: APNs `.p8` in Firebase console → Xcode Push Notifications + Background Modes → Remote notifications → include iOS in `_registers` → run the iOS rows of [`notifications/CHAT_DEVICE_TEST.md`](notifications/CHAT_DEVICE_TEST.md). |
| I2 | **No chat reply bridge** in `AppDelegate` for this PR. Option A uses system-drawn notifications; quick reply is parked on `park/chat-quick-reply`. | After the trip, if native quick reply is built next to `moonbase_ring` / an iOS category without FLN. |

Related: [`notifications/CHAT_NOTIFICATIONS.md`](notifications/CHAT_NOTIFICATIONS.md).
