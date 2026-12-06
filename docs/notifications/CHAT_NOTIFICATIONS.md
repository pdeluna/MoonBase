# Chat message notifications

Branch: `feature/chat-notifications`. Android chat notifications are **system-drawn FCM notification messages** (the same pattern as `notifyCallStarted`). iOS uses the same server shape (APNs alert) and stays gated until the push ungate.

---

## Flow

1. A message document is created under `bases/{baseId}/messages/{messageId}`.
2. `notifyChatMessage` (`onDocumentCreated`, `us-central1`) loads the base, builds recipients (`memberUids` minus `authorUid`), and looks up Android and iOS device tokens.
3. Preview text is built once on the server (trimmed text capped at 200 characters; media and game fallbacks; captioned media as `Photo — …` / plurals / mixed).
4. FCM sends a **notification message** on both platforms:
   - **Android:** `notification.title` / `body` = base name / `Sender: preview`; `android.priority: high`; `ttl` 24 h; `android.notification.channelId: chat_messages_v1`; `tag: baseId`; `visibility: private`. Data keys stay on the message for taps.
   - **iOS:** APNs alert with the same title/body, `sound: default`, `category: CHAT_MESSAGE`, `thread-id: baseId`, plus the same data keys. Inert until devices register for iOS.
5. The OS posts the notification. No Dart background engine runs to draw chat.
6. Tap → `notificationBaseId` (`call_started` or `chat_message`) → `pendingNotificationBaseIdProvider` → select base + Chats tab.
7. Opening a base's chat clears that base's tray entry via `moonbase/chat_notifications` → `NotificationManager.cancel(tag, 0)` (FCM's default id when `notification_id` is unset). Off Android this is a no-op.

Channel `chat_messages_v1` is created in `MainActivity` next to `call_activity`, so chat and calls can be tuned separately in system settings.

---

## Why not app-drawn

A data-only push needs a background Dart engine for every message (and another for every reply). FCM penalizes an install when high-priority pushes do not produce a visible notification (7-day window, per install); that penalty also hits rings. System-drawn notifications let the FCM SDK post them with no app code running. Quick reply, MessagingStyle stacking, and `AndroidConfigV2` were tried on this branch and then parked.

---

## Accepted edges

- Only the newest message per base is shown (each FCM post with the same `tag` replaces the last).
- No in-app banner while MoonBase is open; unread badges will cover that later.
- Foreground `onMessage` ignores `chat_message` on purpose (system tray already handled background/killed; open-app indication is deferred).

---

## Parked

| Parked | Un-park when |
|---|---|
| Quick reply + stacking via native Kotlin next to `moonbase_ring` (branch `park/chat-quick-reply`) | After the trip |
| `AndroidConfigV2` / `RemoteNotification` | After the trip, once the Admin SDK supports it |
| Per-base mute (Part 4) | Next, on this branch |
| Unread badges + in-app indication | Their own PR |
| Emergency owner alert (`isChatMuted(..., { override: true })`) | Its own feature, alongside owner call controls |
| Folding call-started mute into the base mute | The family expects one mute to silence everything |
| Foreground banners on iOS | iOS push is ungated and someone misses messages from another base while in the app |
| Notification Service Extension | Privacy review before any public release |
| Sender avatars, read-state sync, badge counts | Asked for after the trip |

---

## iOS ungate checklist

Upload the APNs `.p8` key in the Firebase console → Xcode: Push Notifications capability + Background Modes → Remote notifications → change `_registers` in `device_registration_repository_impl.dart` to include iOS → run the iOS rows of `CHAT_DEVICE_TEST.md` (including: tapping a chat notification still opens the base — firebase_messaging tap path intact). No reply bridge is required for Option A.
