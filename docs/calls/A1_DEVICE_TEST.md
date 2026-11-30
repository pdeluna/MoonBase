# A1 device test

Philip runs this on real phones. For each check, fill in the phones and OS versions, a result (`pass`, `fail`, or `observed`), and notes. Observational checks use `observed`. Where a line says audio continuing is a fail, a live mic with no notification is a fail.

## Core

1. Two Android phones, same base, different accounts. Start a call. The other phone sees the banner. Join. Both hear each other.
   - Phones and versions:
   - Result: pass
   - Notes: Philip, Nov 29, 2026

2. Mute and speaker on each side. The participant list shows speaking and muted, with the right names.
   - Phones and versions:
   - Result: pass
   - Notes: Philip, Nov 29, 2026

3. Mute, switch to another base, come back. The mute button still shows muted.
   - Phones and versions:
   - Result: pass
   - Notes: Philip, Nov 29, 2026

4. Two calls in a row without restarting the app.
   - Phones and versions:
   - Result: pass
   - Notes: Philip, Nov 29, 2026

5. Leave on both phones. The banner disappears within about two minutes.
   - Phones and versions:
   - Result: pass
   - Notes: Philip, Nov 29, 2026

6. A third account outside the base cannot see the banner.
   - Phones and versions:
   - Result: pass
   - Notes: Philip, Nov 29, 2026

7. Start a call in base A, switch to base B, tap the phone icon. The message is "You're already in a call in another base. Leave it first." The call screen closes.
   - Phones and versions:
   - Result: pass
   - Notes: Philip, Nov 29, 2026

## Lifecycle and privacy

8. Join, then Leave immediately while it shows "Connecting…". The other phone must not list you, and you must not hear them.
   - Phones and versions:
   - Result: pass
   - Notes: Philip, Nov 29, 2026

9. Sign out mid-call. The other phone sees you leave within a few seconds, and the notification disappears.
   - Phones and versions:
   - Result: pass
   - Notes: Philip, Nov 29, 2026

10. Swipe the app away mid-call. The notification disappears, the other phone sees you leave within about a minute, and they can no longer hear you. Audio continuing without a notification is a fail.
    - Phones and versions:
    - Result: pass
    - Notes: Philip, Nov 29, 2026

11. On an Android 11 or older phone, if one is available: press back out of the app mid-call. The notification disappears and the call ends. Audio continuing is a fail. If no such phone is available, say so in notes and leave the result blank.
    - Phones and versions:
    - Result: pass
    - Notes: Philip, Nov 29, 2026

12. Tap Join, then switch to another app before it connects. Note whether the app crashes or the call continues without the notification. Observational.
    - Phones and versions:
    - Result: pass
    - Notes: Philip, Nov 29, 2026

## Background and network

13. Lock one phone mid-call. Audio continues both ways, and the notification is visible with a microphone icon, not a square.
    - Phones and versions:
    - Result: pass
    - Notes: Philip, Nov 29, 2026

14. First call on Android 13 or newer. The notification permission prompt appears once. Denying it still lets the call run.
    - Phones and versions:
    - Result: pass
    - Notes: Philip, Nov 29, 2026

15. Switch Wi-Fi to mobile data mid-call. The status shows "Reconnecting…", then the call recovers.
    - Phones and versions:
    - Result: pass
    - Notes: Philip, Nov 29, 2026

16. A call longer than 15 minutes, with a network switch after minute 15.
    - Phones and versions:
    - Result: pass
    - Notes: Philip, Nov 29, 2026

17. The known bad dual-stack Wi-Fi. Join either works or fails with "Couldn't connect to the call. Try again or switch networks." It never hangs.
    - Phones and versions:
    - Result: pass
    - Notes: Philip, Nov 29, 2026

## Permissions

18. Deny the microphone permission on one phone. Join shows the "Open settings" snackbar and the session returns to idle. Join works after granting. If the denying phone was starting the call, the other phone may show a banner for about a minute. That is expected.
    - Phones and versions:
    - Result: pass
    - Notes: Philip, Nov 29, 2026

19. With a Bluetooth headset, if one is available: note where the audio goes. Observational.
    - Phones and versions:
    - Result: pass
    - Notes: Philip, Nov 29, 2026

## iOS (Mac day)

20. The app launches.
    - Phones and versions:
    - Result: pending (Mac day)
    - Notes:

21. The same core checks, Android to iPhone.
    - Phones and versions:
    - Result: pending (Mac day)
    - Notes:

22. A locked iPhone keeps the audio going.
    - Phones and versions:
    - Result: pending (Mac day)
    - Notes:

23. The microphone prompt shows the calls wording: "MoonBase uses the microphone only during calls you join."
    - Phones and versions:
    - Result: pending (Mac day)
    - Notes:
