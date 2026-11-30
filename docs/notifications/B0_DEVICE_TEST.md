# B0 device test

Philip runs this on real phones after the device rules, the `devices.fcmToken` field override, and `dedupeDeviceToken` are deployed. For each check, fill in the phone and OS version, a result (`pass` or `fail`), and notes. Where a phone for a check is unavailable, say so in notes and leave the result blank.

## Registration

1. **Sign in on phone A.** `users/{uid}/devices/{deviceId}` appears in the Firestore console with `platform: android` and a token.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

2. **Restart the app while signed in.** The same doc's `updatedAt` changes.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

3. **Sign out.** The doc disappears within a few seconds and doesn't come back.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

4. **Sign out during registration.** Sign in on poor network, then sign out within a few seconds. No device doc remains afterwards.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

5. **Sign back in.** A doc appears again (same `deviceId`, a new token).
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

6. **Account switch on one phone.** Sign in as user X, sign out, sign in as user Y. Only Y has a doc for this phone.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

7. **Offline switch.** Sign out while in airplane mode, go back online, and sign in as Y. Pass if either:
   (a) X's doc is removed by `dedupeDeviceToken` (the token was reused), or
   (b) X's doc remains but its `fcmToken` differs from Y's (X's token was deleted at FCM, so nothing reaches this phone).

   In case (b), B1's send cleanup removes X's stale doc on the first send.
   - Phone and version:
   - Result: pass (b)
   - Notes: Philip, Nov 30, 2026

## Permission and other platforms

8. **Permission prompt.** On Android 13+, it appears once on the first base screen. Not now never shows it again. Allow grants it.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

9. **Android version.** The permission prompt appears on Android 13+, and doesn't on Android 12 or below (if a phone is available).
   - Phone and version:
   - Result: skipped (no Android 12 or older phone)
   - Notes:

10. **No sign-in, no token.** A fresh install that never signs in creates no doc.
    - Phone and version:
    - Result: pass
    - Notes: Philip, Nov 30, 2026

11. **iOS (Mac day).** The app launches normally and no device doc is created.
    - Phone and version:
    - Result: pending (Mac day)
    - Notes:
