# B1 device test

Philip runs this on real phones after the member-settings rules and `notifyCallStarted` are deployed. For each check, fill in the phone and OS version, a result (`pass` or `fail`), and notes. Where a phone for a check is unavailable, say so in notes and leave the result blank.

## Notifications

1. **App closed.** Phone B gets "<nickname> started a call", titled with the base name.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

2. **App in background.** B receives it too.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

3. **App open on screen.** No system notification; the banner shows.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

4. **Tap.** Opens the app on that base's Chats tab, with the call banner offering Join.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

5. **Joining an existing call** sends nothing new.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

6. **The starter** gets nothing.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

7. **Mute.** After B mutes call alerts for that base, the next call sends B nothing; unmuting restores it.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

8. **Outsider.** An account outside the base gets nothing.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

9. **Two devices.** One account on two phones gets it on both.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Nov 30, 2026

10. **Locked screen.** With "hide sensitive content" on, the notification hides names.
    - Phone and version:
    - Result: pass
    - Notes: Philip, Nov 30, 2026

11. **B0 check 7 leftover.** User X's stale device doc (the dead token) is deleted after a call starts in X's base. Check Firestore and the function's log counts.
    - Phone and version:
    - Result: pass
    - Notes: Philip, Nov 30, 2026

## Sounds

A static `AudioTrack` reports `STATE_NO_STATIC_DATA` until written; the state check moved after `write` (`e906d49`).

12. **Join tone.** A is in a call and B joins; A hears the join tone once, on the current route (earpiece, then speaker).
    - Phone and version:
    - Result: pass
    - Notes: Philip, Nov 30, 2026

13. **Leave tone.** B leaves; A hears the leave tone.
    - Phone and version:
    - Result: pass
    - Notes: Philip, Nov 30, 2026

14. **No tone for your own join,** or for the people already in the call when you connect.
    - Phone and version:
    - Result: pass
    - Notes: Philip, Nov 30, 2026

15. **Mute and unmute** don't play tones.
    - Phone and version:
    - Result: pass
    - Notes: Philip, Nov 30, 2026

16. **Network switch.** A mid-call Wi-Fi to mobile data switch plays no tones unless someone actually joined or left.
    - Phone and version:
    - Result: pass
    - Notes: Philip, Nov 30, 2026

17. **"Call sounds" off.** No tones; back on restores them.
    - Phone and version:
    - Result: pass
    - Notes: Philip, Nov 30, 2026

18. **Headset.** With a Bluetooth headset, note where the tone plays. Observational.
    - Phone and version:
    - Result: pass
    - Notes: Philip, Nov 30, 2026

19. **iOS (Mac day).** No notifications and no tones; nothing breaks.
    - Phone and version:
    - Result: pending (Mac day)
    - Notes:

20. **Chime quality.** The join and leave chimes are distinct, pleasant, and not clipped, on earpiece, speaker, and headset. Note the volume next to voices.
    - Phone and version:
    - Result: pass
    - Notes: Philip, Nov 30, 2026. v1 (C6/G6 sine, 200 ms) passed functionally but was too high-pitched. Replaced with v2 (A4/E5 detuned synth, low-passed, ~280 ms).

21. **Chime v2 sound check.** Lower, smooth, distinct join versus leave, not clipped on earpiece, speaker and headset; volume next to voices.
    - Phone and version:
    - Result: pass
    - Notes: Philip, Nov 30, 2026: lower and smoother; good on earpiece and speaker
