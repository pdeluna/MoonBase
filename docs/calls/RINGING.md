# Android ringing (B2)

How a MoonBase ring reaches a phone and how it ends. Data shapes live in [FIRESTORE_SCHEMA.md](../FIRESTORE_SCHEMA.md) (`rings/{targetUid}`, `endedReason`, `ring_cancel`). The device run is in [B2_DEVICE_TEST.md](B2_DEVICE_TEST.md).

## Flow
1. `ringCall` (callable) writes `rings/{uid}` as `ringing` and sends a data-only, high-priority `ring` push to the target's Android devices.
2. The app receives it in the foreground listener or the background handler. Both go through `deliverRingPush`. A duplicate or older ring (by `expiresAt`) is ignored.
3. `moonbase_ring` starts `RingService` (a `phoneCall` foreground service). It posts a silent `CallStyle` notification on `ring_service_v1` and plays the ringtone and vibration itself.
4. The ring ends by Accept, Decline, a swipe (fallback only), `ring_cancel`, or the phone's own deadline. Every end path stops the service through `RingNotifier.endRing`.
5. A missed-call notice is posted once by `RingActions.timeout`, or by a `ring_cancel` with reason `cancelled` / `call_ended`. Never after `answered`.

## Key rules
- **Ringtone from a service, not the channel.** Android 15+ notification cooldown softens or mutes channel sounds that follow another MoonBase alert. `ring_default_v1` (channel sound) is used only if the service can't start.
- **Ringer.** Normal: ringtone and vibration. Vibrate: vibration only. Silent or Do Not Disturb: neither (no bypass). Already in a call: one short buzz. Transient audio focus while ringing.
- **Identity vs timing.** `expiresAt` (server time) identifies a ring and is never compared with the device clock. The phone's deadline is `now + clamp(expiresAt - now, 10 s, 30 s)`.
- **Cancel matching.** A cancel stops a ring only if `baseId`, `callId` and `expiresAt` all match. A cancel that arrives first leaves a `cancelled` placeholder so the late ring is skipped.
- **Records.** Ring records live in the plugin's private SharedPreferences (written with `commit()`), so they survive process death. Pruned 10 minutes after their deadline.
- **Replay guards.** Accept intents launched from history, or more than 2 minutes past the deadline (Dart: 2 minutes after `acceptedAtMs`), are ignored.

## Ring screen
`RingFullScreenActivity` is the only MoonBase activity declared to show over the lock screen. It's themed from colours the app sends (`setAppearance`). The answer control is `RingMoonControl`: drag the moon out of its orbit to answer, or down (±60°) to decline. Taps never commit; flicks need travel. The notification's Answer button opens this activity with `EXTRA_AUTO_ACCEPT`.

## Answer without unlocking (B2d)
- Setting: Profile → "Answer calls without unlocking" (per device, default on). Mirrored to the plugin.
- A locked Accept (Android 8.1+, setting on) makes the plugin claim `LockedCall(baseId, callId)` and set `showWhenLocked` / `turnScreenOn` on `MainActivity`. This is the only place those flags are set. The claim is in memory only.
- While claimed, `lockedCallRedirect` allows only `/splash` and that call's route. Back asks for unlock. Ring is hidden.
- The claim ends when the call ends (`endLockedCall`: flags cleared, task moved back, then the app goes `/home`), on unlock (dismiss success, or resume while no longer locked), or when the activity is destroyed.
- Handoff: accepting another base's ring moves the claim. A call screen ends the claim only for its own base and only after its call was active. If leaving the old call fails, locked mode ends.

## Permissions (Android, install-time)
`FOREGROUND_SERVICE_PHONE_CALL`, `MANAGE_OWN_CALLS`, `VIBRATE`, `USE_FULL_SCREEN_INTENT`. Google Play needs a declaration for the `phoneCall` foreground service type before publishing.

## Accepted edges
- Decline is local; the caller sees "No answer" at about 30 s.
- The Ring sheet compares the server's `expiresAt` with the caller's clock (it only drives a label).
- A fingerprint unlock while the call screen covers the lock screen needs one Back press to leave locked mode.
- The fallback channel can still be softened by cooldown.
- iOS doesn't ring yet (B3).
