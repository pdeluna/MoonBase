# Chat notifications device test

Philip runs this on real Android phones after `notifyChatMessage` is deployed and the Option A APK is installed. For each check, fill in the phone and OS version, a result (`pass` or `fail`), and notes. Where a phone for a check is unavailable, say so in notes and leave the result blank.

Option A (system-drawn FCM) rows 1–12 passed on Android, Dec 6, 2026.

## Option A — system-drawn chat

1. **App closed.** Notification shows with the base name and "Sender: preview", and it chimes.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Dec 6, 2026 (Option A)

2. **App in background.** Same.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Dec 6, 2026 (Option A)

3. **Locked screen.** Shows and chimes. With "hide sensitive content" on, the text is hidden.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Dec 6, 2026 (Option A)

4. **MoonBase open on any screen.** No system notification (expected until unread badges).
   - Phone and version:
   - Result: pass
   - Notes: Philip, Dec 6, 2026 (Option A)

5. **Three messages to one base.** One notification showing the newest. A second base gets its own notification.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Dec 6, 2026 (Option A)

6. **Previews.** Text, photo, N photos, video, mixed, game, caption ("Photo — …"), and a long message cut off.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Dec 6, 2026 (Option A)

7. **Tap.** Opens that base's Chats tab, from a cold start and warm.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Dec 6, 2026 (Option A)

8. **Clear on open.** Opening a base's chat clears that base's notification only.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Dec 6, 2026 (Option A)

9. **Audience.** Sender's own other phone: nothing. Outsider: nothing. Edit, delete or react: nothing new.
   - Phone and version:
   - Result: pass
   - Notes: Philip, Dec 6, 2026 (Option A)

10. **Rings and call-started.** Still work, including on a reinstalled phone.
    - Phone and version:
    - Result: pass
    - Notes: Philip, Dec 6, 2026 (Option A)

11. **Screen off 10+ minutes, then send.** The notification arrives within seconds (batching issue gone).
    - Phone and version:
    - Result: pass
    - Notes: Philip, Dec 6, 2026 (Option A)

12. **Game overlay with the keyboard open.** No overflow banner.
    - Phone and version:
    - Result: pass
    - Notes: Philip, Dec 6, 2026 (Option A)

## Mute (Part 4 — after deploy)

13. **Mute 1 hour.** Mute a base for 1 hour → the other phone's messages send nothing; tile shows muted. Unmute → notifications return.
    - Phone and version:
    - Result: Pass
    - Notes: Philip, Dec 6, 2026

14. **Forever and timed copy.** "Until I turn it back on" survives an app restart; timed mutes show "Muted until h:mm".
    - Phone and version:
    - Result: Pass
    - Notes: Philip, Dec 6, 2026

15. **Mute clears tray.** Muting clears that base's existing notification.
    - Phone and version:
    - Result: Pass
    - Notes: Philip, Dec 6, 2026

16. **No clobber.** Call-alert switch still works and doesn't reset the chat mute (and vice versa).
    - Phone and version:
    - Result: Pass
    - Notes: Philip, Dec 6, 2026

17. **Long-press roles.** Non-owner: mute options + Leave; owner: mute options + owner options.
    - Phone and version:
    - Result: Pass
    - Notes: Philip, Dec 6, 2026

## Draft (location-chat extras)

18. **Draft across tabs.** Type in chat, switch to Location and back: the text is still there. Switch bases: each base keeps its own text. Send clears it. Start an edit, leave the tab, come back: the edit is gone and the previous draft is unchanged. Killing the app drops the draft.
    - Phone and version:
    - Result:
    - Notes:

19. **Mentions.** Type `@`. You are not in the list. Pick someone, including a person who has chat muted: their push says "<you> mentioned you:" and arrives. A muted person who was not mentioned gets nothing. Delete the `@Name` before sending: they are not mentioned. The name is highlighted; yours is stronger.
    - Phone and version:
    - Result:
    - Notes:

## iOS (after the ungate)

Rows 1, 2, 5 (thread grouping), 7, 9, 10, plus: tapping a chat notification still opens the base.
