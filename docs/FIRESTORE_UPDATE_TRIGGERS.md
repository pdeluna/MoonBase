# Firestore Update Triggers

**Keep next to:** [`FIRESTORE_SCHEMA.md`](FIRESTORE_SCHEMA.md), [`RESILIENCE_DECISIONS.md`](RESILIENCE_DECISIONS.md)  
**Rules:** [`../firestore.rules`](../firestore.rules), [`../storage.rules`](../storage.rules)  
**Emulator suite:** [`../firestore/tests/`](../firestore/tests/), [`../storage/tests/`](../storage/tests/) (`.\run-tests.ps1`)

Scale-time reference — when each parked Week 3 / Week 5 decision forces a **rule** and/or **test** change. Each row is *what’s parked, and the precise trigger that un-parks it.* Do not re-open these without hitting the trigger.

Locked decisions (why they’re parked) live in [FIRESTORE_SCHEMA.md → Decisions & deferred](FIRESTORE_SCHEMA.md#decisions--deferred). Hang measurements: [RESILIENCE_DECISIONS.md](RESILIENCE_DECISIONS.md).

---

## Quick map

| # | Parked decision | Un-park when… | First change surface |
|---|-----------------|---------------|----------------------|
| 1 | Membership via `get(base)` | Hot read path multiplies base reads | Rules + claims CF + tests |
| 2 | Invite over-admit allowed by rules | “Never exceed `maxUses`” is hard | Rules + CF redeem + invert test |
| 3 | Open `users` read | Sensitive profiles / shared-base privacy | Rules + new deny test |
| 4 | **Resolved:** message text-or-image contract | Fired when cloud chat attachments landed | Rules allow empty text when `mediaPaths` is non-empty; emulator test flipped |
| 5 | Advisory nickname copy | Stale names hurt UX | Fan-out or stricter rules + test |
| 6 | Owner leave / transfer | Handoff/abandon is a feature | Rules transfer branch + tests |
| 7 | `schemaVersion == 1` only | First post-MVP reshape | Rules accept `[1,2]` + coexistence tests |
| 8 | Stories rules commented out | Stories leave local storage | Uncomment + stories deny matrix |
| 9 | Messages rules ahead of feature | Week 4 chat data source lands | Confirm codec + cap mirror |
| 10 | Storage auth-only (no membership) | Media privacy across bases is hard | Claims CF + `storage.rules` + invert tests |
| 11 | Storage delete denied | Author delete or Admin cleanup is a product need | `allow delete` (scoped) or CF + tests |
| 12 | Create-or-return profile write unbounded | When we bound writes | Dart `guard` / write-timeout constant — not rules |
| 13 | Firestore/Storage dual-stack hang (Auth-only SDK fix) | Each FlutterFire / Android BoM release cycle | Re-read release notes; device check on home dual-stack Wi‑Fi |
| 14 | `NetworkFailure` covers four SDK codes | When R2b needs copy or retry to vary by cause | `mapException` + `Failure` hierarchy — not rules |
| 15 | Timeout ordering 15s → 20s → 20s | When any of those three constants is changed | Native retry / `resolveTimeout` / `kGuardTimeout` — never equal on the same call |
| 16 | First-sign-in / fresh-install need a network | Copy, not a timeout change | UX copy — not rules |
| 17 | Calendar `eventCreation` default `'members'` lives in rules **and** Dart | Default changes, or a third policy value is added | Rules `eventCreationPolicy()` + `isValidEventCreation` + `CalendarSettings.defaults` / `EventCreationPolicy` + emulator "no settings doc" test |
| 18 | Event caps 80 / 500 / window 0–365 mirrored in rules and Dart | Any cap changes | Rules `eventFieldsValid` / `isValidWindowDays` + `validators.dart` constants + both test suites |
| 19 | Calendar reminders: `settings/notifications` reserved, nothing built | Delivery mechanism decided (U-7) | `settings/notifications` rules + tests; `events.reminders` additive field. `users/{uid}/devices/{deviceId}` is the push-registration doc, not this slice |
| 20 | Event attachments: entity extension point only | Member documents / pictures on events become a product need | `events.attachmentPaths` additive field (rules hasOnly + Storage path family) — no schemaVersion bump |
| 21 | Calendar feed `limit(200)` client cap | A base's window regularly exceeds 200 events | Pagination in data source — not rules |
| 22 | **Resolved:** "chat untouched" for reactions; R3 flat collection, `message` only | Fired 2026-09-27 (plan rev 2). Re-fires per new target kind (`story`, `comment`, `post`, `event`) | Rules `isShippedReactionTargetKind` + `reactionTargetExists` branch + emulator cases; **no** index change per kind |
| 23 | Rings never bypass Do Not Disturb | Owner call controls add the emergency ring (B-12) | Ring service ringer rules + notification policy access |
| 24 | "Answer without unlocking" is a per-device setting anyone can change | Owner call controls add parent-managed settings | `memberSettings` field + plugin mirror |
| 25 | Decline is local only | Callers need an instant "declined" state | `ringCall` decline action + `endedReason: declined` + sheet label |
| 26 | `phoneCall` foreground service type undeclared to Play | Before the first Play Store release | Play Console declaration (no code) |
| 27 | Location docs outlive removal and `deleteBase`. Leave already deletes the doc | Remove-member UI ships, or `deleteBase` is next changed | Delete `locations/{uid}` in that membership change; add a `deleteBase` sweep. Rules already allow the owner delete |
| 28 | Precise location (`ACCESS_FINE_LOCATION`) has no Play declaration | Before the first Play Store release | Play Console location declaration, or coarse-only plus the location button |
| 29 | geolocator's `GeolocatorLocationService` (`foregroundServiceType="location"`) is merged in but never started | Before the first Play Store release | Remove it with `tools:node="remove"` after a device check that foreground fixes still work |
| 30 | **Resolved on `feat/live-location`:** live location while the app is in the background, while-in-use only | — | No `ACCESS_BACKGROUND_LOCATION`, no iOS Always. Own Android location foreground service, iOS `location` background mode. The validator requires that mode and still forbids both Always strings |
| 31 | Place names are town / district level, looked up offline | Street-level addresses are wanted | A geocoder sees coordinates (Google on Android, Apple on iOS), or offline street data (large) — decide the privacy trade-off first |
| 32 | No "ask for location" | The family wants a fresh location from someone who hasn't opened the app | A push through the Phase B notification path that opens the app; the answer is still a foreground share |
| 33 | **Partly resolved:** the globe stops at region scale; street level is the Google street map (D9) | — | See #35 for an offline street map |
| 34 | Invites can't be revoked or expired from the app, and there's no remove-member UI | Before location sharing is turned on widely on kids' phones, or a code leaks | Invite expiry / revoke UI (rules already allow owner delete and `expiresAt`) + remove-member UI, with #27 |
| 35 | The in-app street map uses Google, which sees the areas viewed | Google seeing viewed areas stops being acceptable, or offline maps are wanted for travel | Offline street packs (OpenStreetMap data per region) from Firebase Storage, drawn with `flutter_map`; replace `LocationStreetMap` |
| 36 | The Android Maps key trusts only this PC's debug SHA-1 (release is signed with the debug key) | Building Android on another computer, or a real release keystore | Copy `debug.keystore`, or a second key chosen per build type in Gradle |
| 37 | The globe's province and state lines and city names cover Canada, the US, Japan and the Philippines only | A sharer lives in or travels to another country | Add the country to `PROVINCE_COUNTRIES` and `CITY_COUNT` in `tool/build_globe_overlay.py`, run it, commit the asset |
| 38 | Workarounds for two `flutter_earth_globe` 2.3.0 bugs: mirrored sun longitude and the atmosphere box shifting the Earth | Any upgrade of `flutter_earth_globe` | Re-test G11 and G17 with each workaround removed; keep only what's still needed |

---

## 1 — Membership via `get(base)`

**Parked as:** option A — `isMember` / `isOwner` call `get()` on the base doc.

**Rules (today):** `firestore.rules` — `isMember` / `isOwner` (~40–50); nested reads that call them (e.g. base read ~97, `members` ~149, `messages` ~252).

**Trigger:** a hot read path multiplies base reads — concretely, Week 4 chat paginating *M* messages does *M* extra base `get()`s, or member lists grow past tens. Watch the usage dashboard for **reads scaling with list size, not query count**.

**Rule change:** `isMember` / `isOwner` read `request.auth.token.baseIds` (custom claims) instead of `get()` — needs a Cloud Function to mint claims on join/leave (**Blaze**).

**Test change:** `authenticatedContext` gains a claims arg; the `get()`-based tests no longer model reality.

---

## 2 — Invite over-admit

**Parked as:** rules authorize a +1 `useCount` bump; client `runTransaction` is the real cap. Suite documents that non-transactional join can over-admit vs `maxUses`.

**Rules (today):** invite update / redeem (~221–243).

**Test (today):** `firestore/tests/firestore.rules.test.js` — `"invite contention…"` asserts over-admit *can* happen (tripwire).

**Trigger:** the moment **“never exceed `maxUses`”** becomes a hard requirement (capped seats). For a family app, likely never.

**Rule change:** revoke client `useCount` writes (owner-only); move redeem to a Cloud Function Admin transaction.

**Test change:** the over-admit test is a tripwire — it currently asserts over-admit happens; when you serialize, that assertion **inverts** to “second join denied.”

---

## 3 — Open `users` read

**Parked as:** MVP ADR — any authenticated user may read profiles by uid.

**Rules (today):** `match /users/{uid}` — `allow read: if isSignedIn();` (~64).

**Trigger:** profiles gain sensitive fields, or privacy shifts to “only people who share a base,” or you leave the closed family circle.

**Rule change:** `isSignedIn()` → shared-base-only (collection-group, denorm, or claims — expensive).

**Test change:** add a “signed-in non-co-member denied reading a profile” case (none today, because it’s intentionally allowed).

---

## 4 — Message cap 4000 + text-or-image

**Trigger fired 2026-09-17:** cloud chat images are live and the Dart
validator already permits media-only messages. Firestore rules now require
`text.size() <= 4000` and `(text non-empty OR mediaPaths non-empty)`.

**Rules (today):** messages create (~299–312).

**Tests (today):** empty text plus an empty path list and `4001` characters are
rejected; `4000` characters and empty text plus a valid same-base image path
are allowed.

**Next trigger:** adding video or richer media metadata. The current cloud
contract remains JPEG image paths only; video needs a schema/path/rules change,
not another text-predicate exception.

---

## 4b — Profile `themeMode` vs live theming

**Parked as:** `users/{uid}.themeMode` is written (default `light` on create) but `ThemeController` still uses SharedPreferences (`theme:$uid`).

**Trigger:** decide cloud theme is source of truth for UI.

**Change:** wire `ThemeController` to profile `themeMode` (read on session / write on toggle). Separate task — see [FIRESTORE_SCHEMA.md](FIRESTORE_SCHEMA.md) Decisions.

---

## 5 — Advisory nickname copy

**Parked as:** `members/{uid}.nickname` is not authoritative; no sync with `users/{uid}.nickname`.

**Schema:** [FIRESTORE_SCHEMA.md](FIRESTORE_SCHEMA.md) — members + Decisions.

**Trigger:** stale names in member lists become a visible UX problem.

**Rule / impl change:** fan-out update to member copies on profile rename, **or** rules requiring copy == profile (extra `get()` per member write).

**Test change:** add a rename-propagates-to-copies test.

**Timing:** post-MVP polish; not before December.

---

## 6 — Owner leave / transfer deferred

**Parked as:** no ownership transfer; no last-owner-leave; do not build.

**Member leave (Dec 2026):** members can leave from the app: long-press a base in the sidebar, then **Leave Base**. `LeaveBase` deletes the member's `locations/{uid}` doc first, because only a member can delete their own, and stops if that fails. Owners aren't offered Leave until this trigger is picked up.

**Rules (today):** no transfer path; base update pins `ownerUid` (~117: `request.resource.data.ownerUid == resource.data.ownerUid`).

**Trigger:** “hand off or abandon my base” becomes a feature.

**Rule change:** add a transfer branch (new owner + role swap in **one transaction**).

**Test change:** owner-transfer and last-owner-leave cases.

---

## 7 — `schemaVersion == 1` hard-required everywhere

**Parked as:** every product doc carries `schemaVersion: 1`; rules require `== 1` on create/update.

**Trigger:** the first time you reshape any document post-MVP.

**Rule change:** accept both during migration (`schemaVersion in [1, 2]`).

**Test change:** v1/v2 coexistence.

This is why the field is on every doc — you’re pre-positioned.

---

## 8 — Stories rules commented out

**Parked as:** stories path reserved in comments only; not created, written, or ruled.

**Rules (today):** commented block (~274–282).

**Trigger:** Phase 2 (Weeks 6–12), when Stories moves off local storage. (Still Angelo’s local-only feature today.)

**Rule change:** uncomment + add TTL / archive / media rules.

**Test change:** stories deny matrix.

---

## 9 — Messages rules are ahead of the feature

**Parked as:** messages collection shaped and ruled; nothing in the app writes there yet. Harmless now.

**Trigger:** Week 4 chat cloud swap.

**Action (no speculative redesign):** confirm the data source writes exactly `authorUid`, `text`, `createdAt`, `schemaVersion` and mirrors the **4000** / non-empty cap (see §4).

---

## 10 — Storage auth-only (no membership)

**Parked as:** MVP ADR — Storage gated by signed-in + path + size/type only; no base membership check (Storage rules cannot read Firestore).

**Rules (today):** [`../storage.rules`](../storage.rules) — `bases/{baseId}/media/{fileName}` read/create/update require `request.auth != null` (+ size/type on write).

**Test (today):** [`../storage/tests/storage.rules.test.js`](../storage/tests/storage.rules.test.js).

**Trigger:** media privacy across bases becomes a hard requirement (cross-base signed-in users must not read/write another base’s media).

**Rule change:** custom claims (e.g. `baseIds`) minted by a Cloud Function on join/leave; Storage rules check `request.auth.token` membership for `baseId`.

**Test change:** authenticated contexts gain claims; add “signed-in non-member denied” cases (none today — intentionally allowed).

---

## 11 — Storage delete denied

**Parked as:** MVP ADR — no client `allow delete`; default-deny. Orphans are cleanup, not data loss.

**Rules (today):** [`../storage.rules`](../storage.rules) — no delete allow under media path.

**Test (today):** `"8 signed-in delete under media path denied (MVP)"`.

**Trigger:** author-scoped media delete or Admin/CF orphan cleanup becomes a product need.

**Rule change:** `allow delete` with uploader/owner check (metadata / claims), **or** leave client deny and delete only via Admin SDK / Cloud Function.

**Test change:** invert or add scoped allow + cross-user deny cases.

---

## 12 — Create-or-return profile write unbounded

**Parked as:** R3 Pass 2 bounds get-only reads (`kGuardTimeout` 20s). First-sign-in `readProfile` create-or-return (transaction set + follow-up get) is a write and stays unbounded. Accepted new-device limitation. Same class as the chat send-hang (write waits on server ack).

**Code (today):** [`ProfileFirestoreDataSource.readProfile`](../lib/features/profile/data/datasources/profile_firestore_data_source.dart) — missing-doc branch `runTransaction` + `after.get()`. Callers wrap the existing-doc get via `guardWithTimeout`; they do not wrap this write.

**Trigger:** when we bound writes.

**Change:** a **write-sized** timeout constant (not `kGuardTimeout`) and a separate task. Interacts with `ChatController.send()` / Firestore write-ack hang and with Storage `maxUploadRetryTime` (60s). Do not reuse the 20s get budget.

**Not a rules or emulator-test change.**

---

## 13 — SDK dual-stack check (Auth-only fix)

**Parked as:** SDK check **2026-08-11**. BoM **34.17.0** / Firestore **26.5.0** / Storage **22.0.1** / Auth **24.2.0**. Auth carries the dual-stack fix ("Fixed authentication timeout on dual-stack Wi-Fi networks caused by long IPv6 timeouts which prevented IPv4 fallback"); Firestore and Storage do not.

**Trigger has not fired.** Re-check each FlutterFire / Android BoM release cycle. Device proof is cold sign-in **and** chat sync / media load on the home dual-stack network ([`RESILIENCE_DECISIONS.md`](RESILIENCE_DECISIONS.md) § Network posture). An IPv4-only network will not fire this trigger.

**Not a rules change.**

---

## 14 — `NetworkFailure` covers four SDK conditions

**Parked as:** `mapException` maps `retry-limit-exceeded`, `unavailable`, `deadline-exceeded`, and `network-request-failed` to [`NetworkFailure`](../lib/core/failure.dart). Distinct from [`NetworkTimeoutFailure`](../lib/core/failure.dart) (Dart `TimeoutException` / `guardWithTimeout` — the Future never completed). Native retry exhaustion is the SDK completing with an error.

**Trigger:** when R2b needs copy or retry behaviour to vary by cause.

**Change:** split the `Failure` hierarchy and/or `mapException` cases. Do not flatten them into `UnknownFailure` (that was the defect).

**Not a rules change.**

---

## 15 — Timeout ordering (never equal on the same call)

**Parked as:** 15s native `maxOperationRetryTime` → 20s `resolveTimeout` → 20s `kGuardTimeout`. Deliberately ordered; never set two of these equal on the same call. Native 15s is the expected Storage terminator; Dart 20s `resolveTimeout` is a backstop if native never returns; `kGuardTimeout` is a get-only Firestore backstop.

`kGuardTimeout` is **per-call, not per-get**. `getInviteByCode` and `getLastAccessedBase` each run two sequential gets under one budget. A single cache fallback can land at 14.9s, so a legitimate pair could exceed 20s. Acceptable for a backstop.

**Trigger:** changing any of the three constants. Re-read [`RESILIENCE_DECISIONS.md`](RESILIENCE_DECISIONS.md) measurements before touching them.

**Not a rules change.**

---

## 16 — Accepted limitations (copy, not bugs)

**Parked as:**

- First-ever sign-in requires a network (create-or-return write is unbounded — §12).
- A fresh install on a bad network reaches `/home` with no bases and no chats.

Both are copy problems, not hangs to timeout-away.

**Trigger:** product wants different copy or an offline-first empty-state for those two paths.

**Home half addressed (calendar PR, bug B-e):** `/home` no longer shows the "No Base Available" create prompt while `basesListProvider` is loading or errored — `CalendarHomeView` branches loading → skeleton, error → "Can't reach MoonBase right now" + Retry, `data([])` → create/join prompt. The login half stays with the auth worker.

---

## 17 — Calendar `eventCreation` default in two places

**Parked as:** rules `eventCreationPolicy()` returns `'members'` when `settings/calendar` is missing; Dart `CalendarSettings.defaults` says the same. Emulator test *"member create ok when no settings doc exists"* and Dart codec test *"missing doc ⇒ defaults"* pin both ends.

**Trigger:** changing the default, or adding a third policy value (e.g. `'owner+adults'`).

**Change:** rules `eventCreationPolicy()` + `isValidEventCreation()`, Dart `EventCreationPolicy` enum + codec mapping, both tests. Do it in one PR.

---

## 18 — Event caps mirrored in rules and Dart

**Parked as:** title 1–80, notes ≤ 500, window days 0–365. Rules `eventFieldsValid()` / `isValidWindowDays()`; Dart `kEventTitleMaxLen` / `kEventNotesMaxLen` / `kCalendarWindowMaxDays` in `validators.dart` (same discipline as the 4000 message cap).

**Trigger:** any cap changes.

**Change:** both sides + both suites in one PR.

---

## 19 — Calendar reminders reserved, not built

**Parked as:** `bases/{baseId}/settings/notifications` is comment-only; `events.reminders` is a reserved additive field. Every event already carries `startAt`, `updatedAt`, `createdBy`, and a stable client UUID so a Cloud Function `onWrite` or a client scheduler can key reminders idempotently. `users/{uid}/devices/{deviceId}` is the push-registration doc (see `FIRESTORE_SCHEMA.md`); it is not this slice.

**Trigger:** U-7 decided — FCM via Cloud Functions (Blaze + Console Cloud Messaging + APNs key) vs device-local scheduled notifications vs none.

**Change:** rules for `settings/notifications` (same owner-write shape as `settings/calendar`), emulator deny matrix, `Failure` types only when a real use case arrives (trigger #14 posture).

---

## 20 — Event attachments: extension point only

**Parked as:** `CalendarEvent.attachments` exists on the Dart entity (always empty; the codec never writes it). No Firestore field, no Storage path, no picker wiring.

**Trigger:** member documents / pictures on events become a product need.

**Change:** `events.attachmentPaths: string[]` additive field (rules `hasOnly` + per-entry path match like `mediaPaths`), a Storage path family under `bases/{baseId}/…`, codec read/write. No `schemaVersion` bump (additive).

---

## 21 — Calendar feed `limit(200)`

**Parked as:** client safety cap on the window query; the UI shows a "more than 200 events in this window" banner instead of paginating.

**Trigger:** a base's window regularly exceeds 200 events.

**Change:** paginate in `CalendarFirestoreDataSource` (cursor on `startAt`). Not a rules change.

---

## 22 — Reactions: "chat untouched" resolved; R3 flat collection

**Was parked as:** Phase 3 blueprint locked reactions to `post` / `story` targets and put chat-message reactions out of scope; no rules, no index.

**Fired:** 2026-09-27 — plan rev 2 D-19 (un-park) + D-20 (R3). Rules add `match /reactions/{reactionId}` under `bases/{baseId}` with deterministic ids, `isValidReactionKind` (six kinds), `isShippedReactionTargetKind` (`message` only), `reactionTargetExists` (`exists(messages/{targetId})`). `firestore.indexes.json` gains `reactions (targetKind ASC, createdAt DESC)`. Emulator suite +14 cases. ADR: [FIRESTORE_SCHEMA.md → Reactions](FIRESTORE_SCHEMA.md#reactions--chat-untouched-un-parked-d-19-storage-r3-flat-per-base-collection-d-20).

**Re-fires when** a new target kind ships (`story`, `comment`, `post`, `event`):

- **Rule change:** add the kind to `isShippedReactionTargetKind` **and** an `exists()` branch to `reactionTargetExists` pointing at that kind's collection — both in the same PR, never one without the other.
- **Test change:** copy the `reactions` describe block's create-ok / missing-target / reserved-kind cases for the new kind.
- **Index:** none — the composite is on `(targetKind, createdAt)`, which already covers a per-kind listener.
- **Dart:** the enum value already exists; flip it from reserved to shipped in `ReactionTargetKind.shipped` and mirror the pinning test.

**Deploy note:** rules and index deploy are Philip's manual steps; the reactions device gate must not start before the Console shows the index **Enabled** (the first live query returns `failed-precondition` until then — the data source maps it to a typed `Failure`).

---

## Rejected approaches

Do not revive without a new ADR. These were rejected against **this** hang:

- **`connectivity_plus` / any OS-level connectivity check** — the OS reports healthy while the socket is dead. That is this exact bug.
- **`setGrpcFlowControlWindow()`** — large-document throughput. Unrelated to connect hangs.

---

## Related

| Doc / path | Role |
|------------|------|
| [FIRESTORE_SCHEMA.md](FIRESTORE_SCHEMA.md) | Shape + Decisions & deferred |
| [RESILIENCE_DECISIONS.md](RESILIENCE_DECISIONS.md) | Hang measurements, red herrings, network posture |
| [`../firestore.rules`](../firestore.rules) | Checked-in Firestore rules |
| [`../storage.rules`](../storage.rules) | Checked-in Storage rules |
| [`../firestore/tests/`](../firestore/tests/) | Firestore emulator deny/allow matrix |
| [`../storage/tests/`](../storage/tests/) | Storage emulator deny/allow matrix |
| [CLOUD_FIRESTORE_TEST_EXPANSION.md](CLOUD_FIRESTORE_TEST_EXPANSION.md) | Broader cloud test expansion plan |

## 27 — Location docs outlive removal and `deleteBase`

**Leave (done):** `LeaveBase` deletes `locations/{uid}` before the membership write, and stops if that delete fails. The member is still a member for that delete.

**Still parked:** there is no remove-member flow on Firestore. The old SharedPreferences `removeMember` does not touch `locations/{uid}`. A doc left behind stays readable by the base, and `deleteBase` still does not sweep `locations` (same as `memberSettings`). The ask push skips a uid that is not in `memberUids`. Once members load, the client hides rows for uids that aren't members. Rules already allow the owner to delete the doc.

**Trigger:** remove-member UI ships, or `deleteBase` is next changed.

**Change:** delete `locations/{uid}` in that membership change; add `locations` to the `deleteBase` sweep. No rules change.

---

## 28 — Precise location has no Play declaration

**Parked as:** the app asks for `ACCESS_FINE_LOCATION` (users can still choose Approximate). Google Play now requires a declaration for precise location, enforced from late January 2027 for apps targeting Android 17. MoonBase isn't on Play.

**Trigger:** before the first Play Store release.

**Change:** fill in the Play Console declaration, or drop to coarse only and use Android's location button.

---

## 29 — geolocator's location foreground service is merged in but unused

**Parked as:** `geolocator_android` declares `GeolocatorLocationService` with `foregroundServiceType="location"`. MoonBase never starts it (no `foregroundNotificationConfig`) and doesn't declare `FOREGROUND_SERVICE_LOCATION`.

**Trigger:** before the first Play Store release (same review as #26).

**Change:** `tools:node="remove"` on that service in the app manifest, then a device check that foreground fixes still work.

---

## 30 — Live location, while-in-use only

**Was parked as:** no `ACCESS_BACKGROUND_LOCATION`, no iOS Always, no location background mode, no foreground service.

**Resolved on `feat/live-location`:** a Live location switch writes `liveUntil` (last movement plus two hours, or three minutes when the debug short-live toggle is on) and updates at most every 10 minutes (one minute with that toggle). Android runs MoonBase's location foreground service (`FOREGROUND_SERVICE_LOCATION`, `stopWithTask`, no `ACCESS_BACKGROUND_LOCATION`). iOS declares the `location` background mode and keeps the while-in-use indicator. The validator requires that mode and still forbids both Always strings. Geolocator's own location service is still not started (#29).

---

## 31 — Place names stop at town / district level

**Parked as:** rows show the nearest populated place within 50 km from a bundled GeoNames list, looked up on the viewer's phone. No service sees coordinates.

**Trigger:** street-level addresses are wanted.

**Change:** either a geocoding service (Android's geocoder sends coordinates to Google, iOS's to Apple), or offline street data per region, which is large. Decide which party, if any, may see members' coordinates before choosing.

---

## 32 — Ask for location, tap to answer

**Resolved for the tap path:** "Ask everyone to update" writes `locationRequests/{uid}` and pushes everyone who is sharing, including a Live phone. Tapping opens Location and refreshes once. A running Live session also writes one fix. No background permission.

**Still parked:** tap-free answers. Android (Phase B) un-parks before or with the first Play release, opt-in only. iOS (Phase C) un-parks when Apple grants `com.apple.developer.location.push`. Both are in [`location/LOCATION_DECISIONS.md`](location/LOCATION_DECISIONS.md). Do not build either until its trigger.

---

## 33 — Globe zoom stops at region scale

**Partly resolved (Dec 2026):** street level is now the Google street map behind the Street button (D9). The globe itself still stops around region scale; its texture can't get sharper without exceeding phones' GPU texture limit.

---

## 34 — Invites and membership can't be managed from the app

**Parked as:** invites can have `maxUses` but the app can't set `expiresAt` or revoke a code, and there's no remove-member UI. With location sharing, a leaked code is more serious than for photos.

**Trigger:** before location sharing is turned on widely on kids' phones, or as soon as a code leaks.

**Change:** invite expiry and revoke in the invites screen (rules already allow owner delete and `expiresAt`), and remove-member UI that also deletes the member's location doc (#27).

---

## 35 — The street map uses Google

**Parked as:** `LocationStreetMap` is the Google Maps SDK. Google sees which map areas are loaded while someone has the street map open, so it can infer roughly where members are. Open in Maps already hands Google exact coordinates.

**Trigger:** that stops being acceptable, or offline maps are wanted for travel.

**Change:** build OpenStreetMap region packs (vector tiles), host them in Firebase Storage, download per region on demand, and draw them with `flutter_map`. Replace `LocationStreetMap` behind the same Street button. Credit OpenStreetMap (ODbL).

---

## 36 — Maps key fingerprints

**Parked as:** the Android key allows `com.deluna.moonbase` with this PC's debug SHA-1. Release builds are signed with the debug key (`build.gradle.kts`), so that one fingerprint covers both.

**Trigger:** building Android on another computer (the map turns grey there), or creating a real release keystore for Play.

**Change:** copy `%USERPROFILE%\.android\debug.keystore` to the other computer, or add the new fingerprint. If the console won't take a second row for the same package, use a second key and pick it per build type through Gradle `manifestPlaceholders`.

---

## 37 — Globe lines and cities for more countries

**Parked as:** `assets/geo/globe_overlay.geojson` has country lines for the whole world, but province and state lines and city names only for Canada, the US, Japan and the Philippines (D10).

**Trigger:** a sharer lives in or travels to another country.

**Change:**
1. Download the three Natural Earth files listed in the tool's docstring.
2. Add the country's ISO code to `PROVINCE_COUNTRIES`, and to `CITY_COUNT` with how many cities to show.
3. Run `python tool/build_globe_overlay.py <folder>` from the repo root.
4. Commit the new asset.

Check the tool's printed list of dropped cities, and the size: the file is about 185 KB now, and province lines for a big country add tens of KB.

---

## 38 — `flutter_earth_globe` workarounds

**Parked as:** two workarounds in `LocationGlobe` (D10):
1. `packageSunPosition` passes the sun's longitude negated, because the shader's day/night test uses its own reversed longitude.
2. `atmosphereThickness: 0`, because a glow box wider than the canvas shifts the drawn Earth against the label layer.

**Trigger:** upgrading the package.

**Change:** read its changelog for these. With each workaround removed in turn, re-run G11 (day side in the right place) and G17 (dots on their cities at zoom 4). Keep a workaround only if its check fails without it.

---

