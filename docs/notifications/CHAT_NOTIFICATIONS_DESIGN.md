# Chat message notifications — design

Branch: `feature/chat-notifications` off `main` (after the location squash-merge).
Status: working design for this PR. Part 5 of the build turns it into `docs/notifications/CHAT_NOTIFICATIONS.md`.
Scope: a notification for every new chat message, stacked per base, tap opens that base's chat, quick reply from the notification, visible on the lock screen. Android works end to end now. iOS gets everything it can without APNs, so turning iOS push on later is a short checklist, not a rewrite.

---

## Timing vs. the Mac day

- Call-started notifications added **no new iOS pod**. They use `firebase_messaging`, which is already in `pubspec.yaml` and `ios/Podfile.lock` (`FirebaseMessaging 12.17.0`); Android's system tray draws them, and iOS is held back only by the Dart registration gate.
- Chat adds `flutter_local_notifications`, which **does** bring an iOS pod, so the committed `Podfile.lock` goes stale. `tool/validate_ios_readiness.dart` doesn't check the lockfile, so the preflight stays green.
- Pin FLN exactly to **`22.3.3`**. Pub.dev's latest (23.x) needs Dart 3.12 / Flutter 3.44; this repo stays on Flutter 3.38.10 / Dart 3.10.9. Everywhere older notes said "FLN 23.x", read 22.3.3.
- The Mac-day SHA is the **git commit on `main`** that both platforms ship from. The location PR (with Parts 12 and 13) is already squash-merged, so the SHA becomes the squash commit of **this** PR, once the push-to-`main` run of "iOS repository preflight" is green on it. A green check on the PR doesn't count, because the squash creates a new commit.
- The Mac day's `pod install` resolves the new pod in the round it already does. Commit the regenerated `Podfile.lock` back from the Mac. Don't hand-edit `Podfile.lock` on Windows.
- No other plugin adds or bumps in this PR.
- If this can't merge before the Mac day, it waits until after the trip: a new pod after the SHA means another lockfile round on the Mac.
- Mac-day risk added: one more pod to compile, and the first compile of the reply bridge in `AppDelegate.swift` (A4). That bridge is inert until push is ungated, so if it fails, delete it and carry on.

## Part A — Design

### A1. Why this can't copy `call_started` exactly

`notifyCallStarted` sends an FCM **notification** message: Android's system tray draws it, and the app can't add actions to it. Quick reply needs a `RemoteInput` action, and "stacked like other messaging apps" needs `MessagingStyle`. So on Android, chat uses the **ring** pattern instead: a **data-only, high-priority** push that the app draws itself.

iOS is the opposite. Data-only (silent) pushes are throttled and never wake a force-quit app, so chat on iOS has to be an **APNs alert** push with a `category` that carries the reply action. The Cloud Function already reads devices per platform, so it builds a different message per platform.

| | Android | iOS (once ungated) |
|---|---|---|
| Push type | data-only, `priority: high`, `ttl` 24 h | APNs alert, `apns-push-type: alert`, `apns-priority: 10` |
| Who draws it | the app, via `flutter_local_notifications` (FLN) | iOS, from `aps.alert` |
| Grouping | one notification per base (`tag = baseId`), `MessagingStyle`, last 6 messages | `thread-id = baseId` |
| Lock screen | channel `chat_messages_v1`, importance high, `visibility: private` (respects the phone's "hide sensitive content", like call alerts) | iOS default (follows the user's Show Previews setting) |
| Quick reply | FLN action with a text input → background Dart isolate | category `CHAT_MESSAGE`, `UNTextInputNotificationAction` → native bridge → the same Dart function |
| Tap | FLN tap → existing pending-base flow | `onMessageOpenedApp` / `getInitialMessage` → existing pending-base flow |

### A2. Server: `notifyChatMessage`

- `onDocumentCreated("bases/{baseId}/messages/{messageId}")`, private, region `us-central1`. A created doc only, so edits, deletes and reactions never notify.
- Recipients: `memberUids` minus `authorUid`, de-duplicated (same helper shape as `recipientUids`).
- Devices: `platform in ["android", "ios"]`. iOS devices don't exist yet (the client gate), so the iOS branch is inert until ungated. Calls and rings stay Android-filtered, so turning the gate on later enables **only** chat on iPhones.
- Preview text (built on the server, one place):
  - text present → trimmed text, cut to **200 chars** with `…` (a 4000-char message would break FCM's 4 KB limit)
  - else one `.mp4` → `Sent a video`; else N `.jpg` → `Sent a photo` / `Sent N photos`
  - `game` present → `Played a game`
- Names: base name (fallback `MoonBase`), sender nickname (fallback `Someone`), same lookups as `notifyCallStarted`.
- Android data keys: `type: "chat_message"`, `baseId`, `messageId`, `baseName`, `senderName`, `preview`, `recipientUid`, `sentAtMs`. All strings.
- iOS: `aps.alert { title: baseName, body: "<senderName>: <preview>" }`, `sound: default`, `category: CHAT_MESSAGE`, `thread-id: baseId`, plus the same data keys.
- Reuses `sendToDevices` (chunking, dead-token cleanup). Logs counts only, never text, tokens, uids or names.

### A3. Client (Android now)

- **One push dispatcher.** `firebaseRingBackgroundHandler` becomes `firebaseBackgroundHandler`, and the foreground `onMessage` listener calls the same `deliverPush(data)`. It routes `ring` / `ring_cancel` to the unchanged `deliverRingPush` and `chat_message` to a new `deliverChatPush`. Only one `onBackgroundMessage` registration is allowed, so routing belongs in one place.
- **Port + adapter, like rings.** Domain port `ChatNotificationPresenter` (`showMessage`, `appendOwnReply`, `clearBase`). Android: `LocalChatNotificationPresenter` (FLN). Everything else: `NoopChatNotificationPresenter`.
- **Stacking uses the live notification as the only state.** To add a message, read the active `MessagingStyle` (`getActiveNotificationMessagingStyle(id, tag: baseId)`), append, keep the last 6, and show it again. No SharedPreferences copy of "unread messages" that could drift from what's on screen.
- **Don't notify for the chat you're looking at.** `visibleChatBaseIdProvider` is **derived** from app lifecycle = resumed, route `/home`, home tab = Chats, and `selectedBaseProvider`. It isn't a flag the chat screen sets and clears. When it becomes a base id, that base's notification is cleared.
- **Taps go through the existing flow.** A chat tap feeds the same `pendingCallBaseIdProvider` → `decideCallOpen` → select base + Chats tab. Rename both to `pendingNotificationBaseIdProvider` / `decideNotificationOpen` in a separate commit. Two pending-base providers would race.
- **Quick reply** runs in one function, `handleChatReply(baseId, recipientUid, text)`, called from FLN's foreground and background response callbacks and, later, from the iOS bridge:
  1. Trim. Empty text → do nothing.
  2. `Firebase.initializeApp` if needed. Don't assign Firestore `settings` here (main.dart allows one assignment site; Android's native default already has persistence on).
  3. `FirebaseAuth.currentUser?.uid != recipientUid` → don't send. Update the notification to "Open MoonBase to reply". This guards against a signed-out user or a different account on the phone.
  4. Send through the real `SendMessage` use case (text only, no reply-to), wired without Riverpod by a small `buildBackgroundSendMessage()` composition function. The message shape has one source of truth: the Dart codec. Not a second writer in Kotlin or Swift.
  5. Take `SendMessage`'s `Either` as it is — no second timeout wrapper. `ChatRepositoryImpl.sendMessage` already bounds the ack at `kChatSendAckTimeout` (8 s) and maps that event to `NetworkTimeoutFailure` ("a Future that never completed"; the write is queued in Firestore's persisted cache). Right → append "You: text" silently. `NetworkTimeoutFailure` → append "You: text (sending when online)". Other Left → "Couldn't send. Open MoonBase to try again."
  6. Don't touch the chat outbox from the background isolate: a second SharedPreferences writer.
- **The Reply action** uses `cancelNotification: false`; FLN's default of `true` would remove the notification before "You: …" can be added.
- **Lock-screen reply gate.** A per-device Profile switch, **"Reply to messages without unlocking"**, sits under "Answer calls without unlocking". It's stored in SharedPreferences as `chat.replyWithoutUnlocking` (same shape as `answer_without_unlocking_prefs.dart`) and defaults to **off**, because some users are kids.
  - Android: FLN 22.3.3 has no "requires unlock" option on actions. Two layers:
    1. Stock Android normally asks for an unlock before inline reply on a secure lock screen. Device row 12 records what each phone does.
    2. Our own check in `handleChatReply`, which runs before step 3: if the setting is off and `isKeyguardLocked` (a new `isDeviceLocked` method on `moonbase_ring`, which already uses `KeyguardManager`), don't send. Update the notification to "Unlock your phone to reply."
  - iOS: the setting decides whether the `CHAT_REPLY` action is registered with `.authenticationRequired`. Flipping the switch registers the category again (`setNotificationCategories` can be called any time), so iOS itself asks for Face ID/passcode and our check never has to throw text away.
- **Channel** `chat_messages_v1` (high importance, default sound) is separate from `call_activity`, so people can tune chat and calls independently in Android settings.

### A4. iOS, staged now and verified after the trip

Built now, and testable or inert without APNs:
- the server iOS payload (unit-tested)
- the `chat_message` tap routing through `onMessageOpenedApp` / `getInitialMessage`
- `handleChatReply` (shared)
- the `CHAT_MESSAGE` category and reply bridge in `AppDelegate.swift`

FLN only routes action responses for notifications **it** created, not remote APNs pushes. So a small native bridge is needed:
- In `application(_:didFinishLaunchingWithOptions:)`, set `UNUserNotificationCenter.current().delegate = self` **before** `GeneratedPluginRegistrant.register(with: self)`. Never reassign it later. That way firebase_messaging captures AppDelegate as the original delegate and forwards to it. This ordering is **unverified until the iOS ungate**.
- At launch, and whenever Dart sends `setReplyWithoutUnlocking`, register `UNNotificationCategory("CHAT_MESSAGE")` with a `UNTextInputNotificationAction("CHAT_REPLY")`. Add `.authenticationRequired` unless the setting is on. Swift keeps the last value in `UserDefaults`, so a background launch registers the right variant before Dart runs.
- In `userNotificationCenter(_:didReceive:withCompletionHandler:)`: if the action is `CHAT_REPLY`, store `{baseId, recipientUid, text}` as a pending reply and notify Dart over `moonbase/chat_reply`. Otherwise call `super`, so firebase_messaging still sees taps.
- On startup and on that event, Dart calls `readAndClearPendingReply` (the same pull pattern as `readAndClearPendingAccept`, because Dart may not be listening yet on a background launch), runs `handleChatReply`, then tells Swift to call the completion handler.

The preflight **does not compile iOS**, so this Swift is first compiled on the Mac day. It's inert until push is ungated. If it fails to build there, delete the bridge block and move on: nothing depends on it before the ungate.

**Ungate checklist (post-trip, with B3):** upload the APNs `.p8` key in the Firebase console → Xcode: Push Notifications capability + Background Modes → Remote notifications → change `_registers` in `device_registration_repository_impl.dart` to include iOS → run the iOS rows of the device test (including: tapping a chat notification still opens the base — firebase_messaging tap path intact).

### A5. Per-base chat mute (Discord-style)

**UI.** Long-press a base in the sidebar already opens `_showBaseOptions` for every member (`refactored_sidebar.dart`). Extend that shared sheet:
- Mute section first (all members): **For 1 hour / 2 hours / 4 hours / 8 hours / Until I turn it back on**. When muted, it shows "Muted until 3:40 PM" (or "Muted") and an **Unmute** row.
- Then the existing owner Update/Delete rows, or Leave for non-owners — unchanged.
- A small muted icon on the tile while muted.
- Muting also clears that base's chat notification on this phone.
- Leave the legacy `base_sidebar.dart` alone.

**Scope.** Chat only. The existing call-started switch stays separate. Discord's server mute covers both; fold them together later if the family expects that.

**Data: one field, no second source of truth.**
- `bases/{baseId}/memberSettings/{uid}.chatMutedUntil`: a timestamp, or absent / `null` for not muted.
- "Forever" is the constant `9999-12-31T00:00:00Z`, defined once in Dart (`kChatMuteForever`) and once in TS. The server check is only `chatMutedUntil > now` and needs no special case. A separate `forever` bool alongside it could contradict the timestamp, so there isn't one.
- Expiry is automatic: nothing clears the field when it lapses.

**Server clock, via a callable.** A client can't write "server time + 2 h": it doesn't know the server time, and its own clock may be wrong. So the write goes through a tiny callable, `setChatMute({ baseId, choice: 1 | 2 | 4 | 8 | "forever" | "off" })`. It checks membership, computes the value with the server's `Timestamp.now()`, and merges it into the doc. Rules deny any client write that touches `chatMutedUntil`, so the callable is the only writer and all the time logic stays on the server.

**Fixing the existing `memberSettings` writes (needed, or the two settings clobber each other):**
- The call switch currently writes the whole doc with `set()`. It must change to `set(..., merge: true)` with only its own field.
- `canWriteMemberSettings` must allow `callStartedMuted` to be missing, since a doc created by the callable won't have it. It must also forbid `chatMutedUntil` in client writes.
- Update `memberSettings.rules` emulator tests to cover each of these.

**Function.** `notifyChatMessage` drops a recipient when `isChatMuted(settings, now, { override })` is true. The `override` parameter is the hook below. In this PR it's always `false`.

### A6. Hook for the planned "among us" / emergency owner alert

- Overriding a mute is a **server-side decision**. It's never a flag a client puts on a message.
- When that feature is built, the owner's alert goes through its own callable (or a rules-gated field only `isOwner(baseId)` can write). The function then passes `override: true` to `isChatMuted`.
- It should post on its own Android channel (`urgent_v1`) so it isn't buried under muted chat. On iOS it would be a `time-sensitive` interruption level, which needs that entitlement at the ungate.
- Nothing here is built now. `isChatMuted(..., { override })` exists and is unit-tested, so the emergency feature plugs in without touching the mute logic.

### A7. Out of scope, parked with triggers

| Parked | Un-park when |
|---|---|
| Emergency owner alert (A6) | Its own feature, alongside the planned owner call controls |
| Folding call-started mute into the base mute | The family expects one mute to silence everything |
| Foreground banners on iOS | iOS push is ungated and someone misses messages from another base while in the app |
| Notification Service Extension (text not sent through APNs) | Privacy review before any public release. Today the text already lives in Firestore (Google); APNs (Apple) is the new party, iOS only. |
| Sender avatars, read-state sync across devices, badge counts | Asked for after the trip |
| Dedup of the rare FCM duplicate | Seen on a device |

---

## Part B — Device test rows (for `CHAT_DEVICE_TEST.md`)

Android, two phones (A sends, B receives):

1. App closed: B gets a notification titled with the base name, sender and text.
2. App in background: same.
3. B has **that base's chat** open: no notification.
4. B is in the app on **another base or tab**: heads-up notification.
5. Three messages in a row stack into one notification with three lines. A second base gets its own notification.
6. Photo, video and game messages show "Sent a photo", "Sent a video" and "Played a game". A 1000-char message is cut off.
7. Tap opens that base's Chats tab (cold start and warm).
8. Opening the chat clears its notification.
9. Quick reply, unlocked: A receives it; B's notification shows "You: …" with no second sound.
10. Quick reply with the app swiped away: it still sends.
11. Locked screen: the notification shows; with "hide sensitive content" on, the text is hidden.
12. Quick reply from the locked screen: note what the phone does (reply or ask to unlock).
13. Reply on bad Wi-Fi or in airplane mode: "sending when online", and it arrives once the network is back. No duplicate.
14. The sender's own other phone gets nothing. An outsider gets nothing.
15. Editing, deleting or reacting to a message sends nothing new.
16. Ring and call-started notifications still work (regression check).
17. With "Reply to messages without unlocking" **off**, a reply from the locked screen asks for an unlock (OS) or shows "Unlock your phone to reply" (our check), and nothing is sent unlocked.
18. With that setting **on**, the reply sends from the locked screen. If row 12 showed that the phone always demands an unlock anyway, note it.
19. B mutes the base for 1 hour: A's messages send B nothing, and the tile shows the muted icon. Unmute: notifications are back.
20. Mute "until I turn it back on" survives an app restart. The other mute lengths show "Muted until …" with the right time.
21. B's call-alert switch still works after muting chat, and muting chat doesn't change it (no clobbering).
22. A non-owner's long-press shows only the mute options; an owner sees the mute options plus the existing owner options.

iOS (after the ungate): rows 1, 2, 5 (thread grouping), 7, 9, 10, 11, 17, 18, 19, plus: tapping a chat notification still opens the base (firebase_messaging tap path intact after the AppDelegate delegate ordering).
