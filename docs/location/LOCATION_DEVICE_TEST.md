# Location sharing: two-device test

Two physical Android phones, **A** and **B**, signed in as different members of one base (the emulator isn't used for network-sensitive tests). The iPhone pass happens on the Mac day. The Part 1 rules must be deployed first.

Tick each line, and note the build and the date.

## Basics

- [ ] **L1.** The bottom bar reads Home, Chats, Location, Profile. Opening a call notification still lands on Chats.
- [ ] **L2.** A turns the switch on. The dialog names the base. A taps Share, the phone asks for location, and A picks Precise and While using the app. A's row appears as "You, just now" on A, and as A's nickname on B within a few seconds.
- [ ] **L3.** B taps Open in Maps on A's row. Google Maps opens with a pin at A, and the link holds only coordinates.
- [ ] **L4.** A turns the switch off, with no dialog. A's row disappears on A at once and on B within seconds. The Firestore console shows `bases/{baseId}/locations/{A's uid}` gone.

## Permissions

- [ ] **L5.** On a fresh permission state, A picks Approximate in the OS prompt. A's row shows "approx." on both phones.
- [ ] **L6.** A denies the prompt. A snackbar shows "MoonBase needs location access…" with Try again. A denies again, so it's permanently denied: the snackbar shows Open settings, which opens MoonBase's app settings.
- [ ] **L7.** A turns location off in quick settings, then tries to share. The snackbar says location is off, with Open settings, which opens the phone's location settings.
- [ ] **L8.** A is sharing. A revokes MoonBase's location permission in Settings, then reopens MoonBase. **No permission dialog appears.** The automatic refresh fails quietly, and A's row keeps aging on B.

## Automatic refresh

- [ ] **L9.** A is sharing. A sends MoonBase to the background for more than 2 minutes, moves a little, and reopens it. On B, A's row resets to "just now".
- [ ] **L10.** A reopens MoonBase again within 2 minutes. On B, A's time keeps aging, because there was no new write.
- [ ] **L11.** A shares in base X only, then switches to base Y. Nothing is written in Y (check the console).
- [ ] **L12.** A force-quits MoonBase. On B, A's row keeps aging and never updates. Nothing runs in the background.

## Bad networks

- [ ] **L13.** A turns on airplane mode and turns the switch off. Within about 20 s, A sees "Saved on this phone. It'll sync when you're back online." A's row is gone on A; B still shows it. A reconnects, and the row disappears on B.
- [ ] **L14.** On the dual-stack home Wi-Fi, open the Location tab. If Firestore hangs, the list still shows from cache under "Showing locations saved on this device." It works normally on mobile data.

## Globe

- [ ] **G1.** The Location tab shows Earth at night on a starfield, with a labelled pin per sharer. On opening, it turns to face you, or the newest sharer if you aren't sharing.
- [ ] **G2.** Drag turns the globe and pinch zooms it, stopping around city level. **A horizontal swipe on the globe turns it and doesn't open the base sidebar.** A swipe on the list still opens the sidebar.
- [ ] **G3.** Tapping a row (not Open in Maps) turns the globe to that member. Tapping the same row again after dragging away turns back.
- [ ] **G4.** Your pin is blue and larger. Pins older than an hour are faint.
- [ ] **G5.** In airplane mode, the globe still renders fully; it uses no network.
- [ ] **G6.** On the older phone, dragging feels smooth and opening the tab doesn't stutter for long. Leaving the tab stops all globe work.

## Not covered here

- Dimming after 60 minutes, which unit and widget tests cover. Optionally, check that a row older than an hour is dimmed.
- iPhone: the permission prompt text, Precise on and off, and Open in Maps opening Google Maps or Safari. This happens on the Mac day.
