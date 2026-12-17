# MoonBase 1.0.0 (1): release build issues

Builds: Android `v1.0.0+1` (`909df81`), iOS `ios-v1.0.0+1` (`3155ac0`). Distributed with Firebase App Distribution, Dec 7, 2026.

## Next update: plan (added Dec 10, 2026, from in-flight notes)

**Priority fixes (next build):**
1. iOS keyboard can't be dismissed after tapping the input without sending → **R6**
2. iOS ad hoc build still asks for Developer Mode → **R1** (not a code fix; see the corrected R1)
3. Permission dialogs → **R9** (new)
   - Request all permissions together where possible
   - On iOS, call the system permission prompt directly instead of showing an app dialog, so MoonBase appears in its Settings permission list
4. Deleting a base → **R7**

**Cosmetic:**
1. The base sidebar opens too easily, especially on the Location tab: dragging the globe often opens it → **R10** (new)
2. Remove the sign-out button from chat. Keep it only in Profile → **R5** (decision made)

**Feature changes (critical for the next update):** see **F1–F5**
- F1: live background location updates (a separate setting)
- F2: deleting a base works correctly (same as R7)
- F3: reveal the password while typing
- F4: password reset
- F5: joining without an email

**Order of work:** Cursor prompt 1 covers R6, R7, R9 (Dart, plus iOS plist/Podfile edits staged on Windows). R1 is a distribution change, not code. Prompt 2 will cover R5 + R10 + F3 + F4 (small). F1 and F5 need design decisions first.

| # | Issue | Platform | Severity | Needs |
|---|---|---|---|---|
| R1 | Developer Mode prompt after install | iOS | High (blocks install) | Tester enables Developer Mode now; move to TestFlight |
| R2 | Same mix-up risk on Android | Android | Check | Verification |
| R3 | App named "moonbase_skeleton" | Both | Medium (visible) | Next build per platform |
| R4 | Cosmetic leftovers | Both | Low | Next build |
| R5 | Sign out has no confirmation / sits in chat | Both | Medium (easy misclick) | Dart only |
| R6 | Keyboard can't be dismissed in chat | iOS | **Priority** | Dart only |
| R7 | Deleting the base you're on leaves a black screen | Both | **Priority** (app unusable until restart) | Dart only |
| R8 | Renaming a base doesn't show the new name | Both | Medium | Dart only |
| R9 | Permission prompts: piecemeal, and iOS app missing from Settings list | Both (iOS worse) | **Priority** | Dart + Info.plist/Podfile |
| R10 | Base sidebar opens by accident (esp. Location tab globe) | Both | Low (cosmetic) | Dart only |

## R1: iOS app asks for Developer Mode after installing from App Distribution

**Status:** **corrected Dec 10.** Still happening on tester phones. The earlier diagnosis was wrong.

**Correction:** the earlier entry said a distribution-signed build never asks for Developer Mode, and blamed an old development build left on the phone. That assumption is false. Apple's documentation says that on iOS 16 and later, **any** app installed from an IPA (ad hoc included) needs Developer Mode turned on. Firebase App Distribution's iOS troubleshooting page lists the same requirement. So the verified ad hoc IPA (production `aps-environment`, `get-task-allow` = false, Ad Hoc profile with all 4 UDIDs, matching SHA-256) is fine, and the prompt is expected behaviour. Code can't fix it.

**Now (per tester):** Settings → Privacy & Security → Developer Mode → on → restart → confirm. If the toggle isn't there, open the app once (the prompt adds the toggle), or connect the phone to the Mac with Xcode open, which adds it.

**Real fix:** TestFlight. TestFlight builds don't need Developer Mode, and testers don't need registered UDIDs. TestFlight was parked post-MVP. **This is its un-park trigger**, now that the paid developer account exists. Needs: an App Store Connect app record, an App Store export (not ad hoc), and an upload from the Mac. Testers join by email or public link (external testing needs a short beta review). Log the decision in `IOS_DECISIONS.md`.

**Process points that still hold:**
- Bump the build number on every distributed build (`--build-number 2` and up).
- Never install development builds on tester phones (it adds an Apple Development profile and a "Open instead of Install" mix-up).
- Verify the IPA before upload, and delete superseded releases.

## R2: same class of risk on Android (check)

**Status:** to verify.

Android has no Developer Mode, but the same mix-up shows up differently:
- **Signature conflict:** phones that got a debug-signed build (`adb install` of `app-debug.apk`, `flutter run`) can't install the upload-key-signed release over it ("App not installed" / package conflicts). Uninstall first. Release signing has no debug fallback: `build.gradle.kts` requires `key.properties`.
- **Same version code:** App Tester may treat a re-upload with the same versionCode as already installed.
- **Version mismatch:** `pubspec.yaml` says `0.1.0+1`, but the tag is `v1.0.0+1`. If the APK was built without `--build-name 1.0.0`, Android shows 0.1.0 (1) while iOS shows 1.0.0 (1).

**Check:** download the APK from the App Distribution release, then run `aapt dump badging` (versionName, versionCode, application-debuggable) and `apksigner verify --print-certs` (the signer must not be `CN=Android Debug`).

**Release build:** `tool/build_android_release.ps1` builds a signed, obfuscated, per-ABI APK and prints each APK's size plus `apksigner verify --print-certs` on the arm64 APK. `android/key.properties` must exist (gitignored). There is no debug-signing fallback.

The script writes Dart symbols to `build/symbols/<pubspec version>` (for `1.0.0+2`, `build/symbols/1.0.0+2`). Copy that folder out of `build/` before the next `flutter clean` or another build of the same version. Without those files an obfuscated crash stack cannot be decoded. Do not commit the symbols or `key.properties`.

## R3: app still named "moonbase_skeleton"

**Status:** done in code on `fix/release-priority-1` (Dec 12). The launcher label and both iOS bundle names are `MoonBase`. The Dart package name stays `moonbase_skeleton`. Android shows it on the next build. iOS needs a Mac build.

The scaffold's project name is still used as the user-facing app name in several places:

| Where | Current value | Shown as | Fix |
|---|---|---|---|
| Android launcher label: `android/app/src/main/AndroidManifest.xml`, `<application android:label=…>` | `moonbase_skeleton` | **Name under the icon on Android, and in Settings → Apps** | `android:label="MoonBase"` |
| iOS `CFBundleName`: `ios/Runner/Info.plist` | `moonbase_skeleton` | Places iOS uses the short bundle name (some system screens, crash reports) | `MoonBase` |
| iOS `CFBundleDisplayName`: `ios/Runner/Info.plist` | `Moonbase` | Name under the icon on iPhone | `MoonBase` |
| IPA file name (`moonbase_skeleton.ipa`) and the Dart package name: `pubspec.yaml` `name:` | `moonbase_skeleton` | Only the build file name and imports, not users | **Leave as is.** Renaming the package changes every `package:moonbase_skeleton/...` import; do it only as its own refactor, if ever. |

The in-app title (`MaterialApp(title: 'MoonBase')` in `lib/app.dart`) is already correct. The Android label change needs a new Android build. The two `Info.plist` changes need a new iOS build (a Mac session). Bump the build number for both.

## R4: cosmetic, for the next build

**Status:** done in code on `fix/release-priority-1` (Dec 12). Version is `1.0.0+2`. The description describes MoonBase. The iOS launch screen is a named color: white, and `#1A1C2C` in dark mode. Android verified; iOS check pending Mac build.

- The Flutter placeholder launch images are gone. `LaunchScreen.storyboard` is only the named color.
- `pubspec.yaml` version should become `1.0.0+1` (then bump), so builds don't depend on `--build-name`.
- `pubspec.yaml` `description:` still describes the skeleton; update it with the R3 changes.

## R5: sign out happens immediately, with no confirmation

**Status:** done in code on `fix/release-priority-1` (Dec 12). Home app-bar sign-out removed in `bd72fee`. Profile → Log out confirms before the existing logout. Android verified; iOS check pending Mac build.

**What happens:** tapping sign out logs out straight away. The home screen's app-bar sign-out icon (`Icons.logout_rounded`, `lib/legacy/screens/home_screen.dart`, around line 133) sits right next to the call button, so it's easy to hit by accident. Profile → "Log out" (`lib/legacy/screens/profile_screen.dart`) behaves the same.

**Why it matters:** signing out also unregisters the device from push, so an accidental tap silently stops notifications until the person signs back in.

**Fix:**
- Remove the app-bar sign-out icon from home/chat.
- Profile → Log out keeps working, behind a `confirmSignOut(BuildContext)` dialog: "Sign out of MoonBase?" / "You won't get notifications on this phone until you sign in again." / Cancel, Sign out. The existing logout sequence runs only on confirm.
- Widget tests: Cancel does nothing; Sign out calls logout once; the home app bar has no sign-out action.

## R6: iOS keyboard can't be dismissed in chat

**Status:** done in code on `fix/release-priority-1` (Dec 12). Composer tap-outside and send/attach focus are in `917103e`. The message list, Toybox, base dialogs, sign-in, sign-up, and the event editor dismiss the same way. A game on stage does not dismiss the composer. Android verified; iOS check pending Mac build.

**What happens:** tapping the chat text field and not sending leaves the keyboard up. Tapping elsewhere doesn't close it, and there's no dismiss button.

**Where:** the composer `TextField` in `lib/features/chat/presentation/widgets/message_composer.dart` (around line 226), and the message list `ListView.builder(reverse: true)` in `lib/features/chat/presentation/screens/chat_screen.dart` (around line 819).

**Fix (both together, small):**
- On the composer `TextField`: `onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus()`, so tapping anywhere outside the field closes the keyboard.
- On the message `ListView.builder`: `keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag`, so scrolling the messages closes it, like most chat apps.
- Check the same on the Toybox sheet's text fields (`toybox_sheet.dart`) and any other text inputs (edit-message, base create/rename/join dialogs, auth forms).
- Leave the game overlay's keyboard behaviour alone: games arriving while typing must not close the keyboard (see the game stage fix).
- Device check on iPhone: tap the field, tap a message, and the keyboard closes; tap the field, scroll the list, and it closes; sending still works with one tap.

## R7: deleting the base you're currently on leaves a black screen

**Status:** done in code on `fix/delete-base-and-password` (Dec 13). Deleting or leaving the current base clears the selection and last-accessed before the write, and shows the no-base screen. It does not switch to another base. A failure puts both back and keeps the dialog open. Offline, both refuse before any write ("You need a connection to delete this base" / "You need a connection to leave this base"). Leftover Firestore and Storage cleanup is R7b, in this branch and not deployed. Device check still open.

**What happens:** an owner deletes the base they're viewing (long-press → Delete Base → confirm). The base is deleted, but the screen goes black. The app has to be force-closed and reopened.

**Cause:** Delete doesn't do the clean-up that Leave does. It's a two-things-that-must-agree bug: two dialogs each carry their own copy of "move off this base", and they've drifted apart.
- `LeaveBaseDialog._moveOffLeftBase` (`lib/features/bases/presentation/widgets/leave_base_dialog.dart`, around line 62) checks the **effective** base (selection or last-accessed fallback) and, if it's the one being left:
  - picks the next base
  - sets `selectedBaseProvider` to it
  - saves it as the last-accessed base
  - invalidates `lastAccessedBaseProvider`, then `basesListProvider`
- `DeleteBaseDialog._deleteBase` (`lib/features/bases/presentation/widgets/delete_base_dialog.dart`, around line 50), **after** the delete has finished:
  - invalidates `basesListProvider`
  - sets `selectedBaseProvider` to `null`, but only if the explicit selection is this base. It doesn't check the last-accessed fallback.
  - It never updates or invalidates the last-accessed base, and never moves to another base.
- `effectiveSelectedBaseProvider` (`sidebar_providers.dart`, around line 48) falls back to the last-accessed base whenever the selection is null. Until the base list reloads, that's still the deleted base. If the base was showing through the fallback (no explicit selection), nothing is cleared at all.
- So the chat, call, calendar and location screens keep (or reopen) listeners on a base that no longer exists, and get permission-denied errors. An unhandled error while building a widget renders as a blank grey/black screen in release builds (Flutter's release-mode error widget), which matches what testers see.
- Ordering makes it worse: the delete runs **before** anything moves off the base, so the open listeners are still attached when the documents disappear.

**Fix:**
1. One helper, `moveOffBase`, used by Leave and Delete. If the effective base is the one being left, it sets the selection to null and clears last-accessed in memory and in prefs before the write. It does not pick another base. Leaving or deleting some other base does not move you.
2. On failure, the previous selection and last-accessed are put back and the dialog stays open.
3. With no effective base, Home shows `NoBaseView`. Chat, location, and the app bar already ask you to pick a base.
4. Chat drops its message and reaction subscriptions when the effective base becomes null. Calendar, location, and the call banner already show an error or nothing when the feed fails, which covers the other phone still pointed at the deleted base until its one-shot base list reloads.
5. Tests: delete of the selected base, delete of the last-accessed fallback, delete of a different base, delete of the last base, a failed delete restores both, leave of the current base matches delete, leave of another base does not. Device checks: owner deletes the current base with another base available, then with none; a second phone is viewing chat, calendar, and location when it is deleted.
6. Before moving off, delete and leave read the base from the server (`Source.server`, 20s cap). Airplane mode shows the connection sentence and does not queue the write. Firestore persistence is on, so a `batch.commit` or document `delete` that had already been accepted would sync after reconnect; the server read is what stops that. Leave is a transaction, which the SDK does not queue, but it has no app timeout, so the same gate covers it.
7. Post-trip, not in this change: once `cleanupDeletedBase` is deployed, client delete can shrink to deleting the base doc and its `inviteCodes`. The function sweeps the rest. That is one write, so a failure cannot leave a partial delete.

## R7b: leftover Firestore and Storage after a base is deleted

**Status:** done in code on `fix/delete-base-and-password` (Dec 12). Not deployed. `cleanupDeletedBase` runs in `us-central1` when `bases/{baseId}` is deleted. It deletes remaining descendants (messages, locations, member settings, reactions, calls including private docs and rings, locks), top-level `inviteCodes` whose `baseId` matches, and Storage under `bases/{baseId}/`. The prefix has a trailing slash and is built only from the path parameter, so `abc` does not delete `abcd`. A second run does not throw. Deploy when asked: `firebase deploy --only functions:cleanupDeletedBase --project moonbase-aaff7`.

## R8: renaming a base (long-press → Update) doesn't show the new name

**Status:** done in code on `fix/release-priority-1` (Dec 12). Save waits for the rename, updates the selected name, and stays open on failure. Android verified; iOS check pending Mac build.

**What happens:** the owner long-presses a base → Update → enters a new name → Save. The dialog closes, but the old name stays in the sidebar and the base header.

**Cause:** the rename is most likely saved, but nothing on screen reloads it, and any error is hidden.
- **The base list is loaded once, not live.** `basesListProvider` (`sidebar_providers.dart`, around line 27) is a one-shot `FutureProvider`, not a Firestore stream. Create, join, leave and delete all call `ref.invalidate(basesListProvider)` afterwards. `UpdateBaseDialog._updateBase` (`lib/features/bases/presentation/widgets/update_base_dialog.dart`, around line 87) **never does**, so the sidebar keeps the old name until something else reloads the list or the app restarts.
- **The selected base is a stale copy.** `selectedBaseProvider` holds a `Base` object with the old name, so the header and anything else reading the selection keep the old name even after the list reloads, until a different base is tapped.
- **Errors are invisible.** The Save button pops the dialog **first**, then awaits `_updateBase()`. By the time the result comes back, the dialog is unmounted, so both the success snackbar and `showFailureSnackBar` are skipped (`if (mounted)`). If the write ever fails (permissions, network, the dual-stack hang), the owner sees nothing at all.
- The write itself looks right: `BaseFirestoreDataSource.renameBase` updates only `name`, and the base `allow update` rule lets the owner change it. To confirm, rename a base, then check `bases/{baseId}.name` in the Firestore console. If the console shows the new name, the bug is purely the missing refresh.

**Fix:**
1. In `UpdateBaseDialog`, run the update **before** closing: show progress on Save, `await` the update, then pop on success. On failure, keep the dialog open and show the error, like `DeleteBaseDialog` does.
2. On success: `ref.invalidate(basesListProvider)`, and if `selectedBaseProvider` (or the last-accessed base) is this base, replace it with a copy carrying the new name, or re-read it from the refreshed list. Then invalidate `lastAccessedBaseProvider`.
3. Longer term (post-trip, logged here only): make the base list a Firestore stream, so renames, joins and leaves from **other** phones show up without manual invalidation. Today a member never sees the owner's rename until their list reloads.
4. Tests:
   - Save calls rename once, invalidates the list, and updates the selected base's name.
   - A failure keeps the dialog open with the error shown.
   - Device check: the owner renames, and the sidebar and header update immediately; a second phone shows the new name after reopening the app (or immediately, once the list is a stream).

## R9: permission prompts (all at once where possible; iOS must use the system prompt)

**Status:** done in code on `fix/release-priority-1` (Dec 12). The iOS prompt follows the OS status (`8165816`). The automatic location prompt only runs while the Location tab is visible (`bd72fee`). Android verified; iOS check pending Mac build.

**What's wrong:**
- Permissions are asked one at a time, scattered across features, sometimes behind the app's own dialog.
- On iOS, an app is added to **Settings → MoonBase** for a permission only after it has actually called the system request for it **and** the matching `Info.plist` usage string exists. If the app shows its own "go to Settings" dialog without calling the system request first, MoonBase never appears in that list, so the tester has nothing to turn on.
- **Likely root cause to check first:** if the app uses `permission_handler`, iOS permissions are compiled out unless enabled as `PERMISSION_*=1` macros in the `ios/Podfile` `post_install` block. Without them, `request()` returns `permanentlyDenied` straight away, no system prompt shows, and the app is never listed in Settings. Exactly the symptom.

**Platform limits on "blanket accept":** neither OS has one dialog for several permissions. The closest version is one MoonBase explainer screen ("MoonBase needs: notifications, camera, microphone, photos, location"), then a single Continue that fires the system prompts back-to-back. Background location can't be part of this batch (see F1).

**Fix:**
1. Inventory every permission the app uses (notifications, camera, microphone, photos/media, location when-in-use), where each is requested, and through which package.
2. One permissions service in the data layer behind a port (domain never sees the package): `request(Set<AppPermission>)`, `status(AppPermission)`, `openSettings()`.
3. iOS: every request calls the system prompt first. Only after a real `permanentlyDenied` does the app offer "Open Settings". Confirm Podfile macros and `Info.plist` strings for every permission used.
4. One first-run explainer + batched request (after sign-in, before first base use). Feature screens still request just-in-time if a permission was skipped (e.g. opening the Location tab with sharing on requests location immediately).
5. Tests: service unit tests with a mocked platform; widget test for the explainer. Device check on a **fresh install** on iPhone: system prompts appear, and MoonBase appears in Settings with each permission listed; same on Android.

## R10: base sidebar opens by accident (Location tab globe)

**Status:** open (added Dec 10). Cosmetic. Cause found in code; not fixed yet.

**What happens:** the base sidebar opens too easily. On the Location tab, dragging the globe often opens it instead of rotating the globe.

**Cause:** `RefactoredSwipableBaseSidebar` (`lib/features/bases/presentation/widgets/refactored_swipable_sidebar.dart`) wraps the whole shell in one horizontal drag. A sideways drag anywhere on the child, including a pan on the Location globe, can open the sidebar. It is not a Scaffold drawer.

**Fix:** disable the sidebar's drag-to-open while the Location tab is showing (the menu button still opens it), and narrow the edge-drag width elsewhere. Device check: panning the globe from near the left edge never opens the sidebar; the sidebar still opens by button everywhere and by edge swipe on other tabs.

## Feature changes for the next update (F1–F5)

### F1: live background location updates (separate setting)
- New per-user setting, separate from "Share my location": off by default.
- Needs a design note before Cursor:
  - iOS: "Always" needs a second, separate prompt after "When In Use", the `location` background mode, and `NSLocationAlwaysAndWhenInUseUsageDescription`. iOS can later ask the user to confirm keeping it on.
  - Android 10+: `ACCESS_BACKGROUND_LOCATION` is requested separately from foreground location; on Android 11+ the user must pick "Allow all the time" in Settings. Needs a foreground service with a persistent notification.
  - Update frequency vs battery (significant-change / distance filter, not continuous GPS).
  - Child safety: background location of children is the most sensitive data MoonBase would hold. Keep it opt-in per user, visible to that user while on, and easy to switch off.
  - Google Play has a background-location policy (prominent disclosure + declaration) that applies once the app goes to Play; App Distribution doesn't need it.

### F2: deleting a base works correctly
Same as **R7**.

### F3: reveal password while typing
**Status:** done in code on `fix/delete-base-and-password` (Dec 12). Sign-in and sign-up password fields start hidden. The eye shows the password, and a second tap hides it. The eye does not submit the form. There is no change-password screen. Device check still open.

### F4: password reset
"Forgot password?" on sign in → `sendPasswordResetEmail`. Show the same confirmation whether or not the email exists (no account probing). Small. **Depends on F5:** accounts without an email can't reset this way.

### F5: joining without an email
Needs a design decision before any code (it changes auth). Options to weigh:
- Username + password, mapped to an internal pseudo-email for Firebase Auth. Familiar flow; no self-service reset (F4 can't email them), so an owner/parent-assisted reset would need a Cloud Function.
- Anonymous auth on join, linked to a credential later. Simplest; the account is lost on uninstall if never linked.
- Phone-number auth. Real recovery path; SMS costs on Blaze, and not every child has a number.
Child safety and recovery are the deciding inputs.
