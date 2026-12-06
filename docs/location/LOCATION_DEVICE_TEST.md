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

- [ ] **G1.** The globe fills the top three quarters of the Location tab: Earth at night on a starfield, with a labelled pin for every sharer. On opening, it flies in to you (or to the newest sharer if you aren't sharing) and ends at region scale.
- [ ] **G2.** Tapping a row flies the globe to that member: it turns and zooms together, pulling back halfway on long flights (for example Winnipeg to Manila). Tapping a pin does the same.
- [ ] **G3.** Every sharer's pin and name label stays on without tapping. Pins on the far side of the Earth are hidden until the globe turns to them.
- [ ] **G4.** Drag turns the globe and pinch zooms. **A horizontal swipe on the globe turns it and doesn't open the base sidebar.** A swipe on the list still opens the sidebar.
- [ ] **G5.** The list keeps to the bottom quarter and scrolls when there are more sharers than fit. Pull-to-refresh still works on it. The switch floats at the top of the globe.
- [ ] **G6.** Your pin is blue and larger. Pins older than an hour are faint.
- [ ] **G7.** In airplane mode, the globe still renders fully; it uses no network.
- [ ] **G8.** On the older phone, flights look smooth and opening the tab doesn't stutter for long. Leaving the tab stops all globe work.
- [ ] **G9.** Each sharer is a map pin whose tip sits on their location, and it keeps the same size at every zoom. Zoomed all the way out, names are hidden (except the member last picked); pinch in and names appear from about country scale. Tapping a pin flies to that member.
- [ ] **G10.** Each row shows "near ..." with a sensible town or district next to the name. In airplane mode, place names still show; the lookup uses no network.

## Street map

- [ ] **S1.** With sharers, a **Street** button sits at the bottom right of the globe. It opens a Google street map on the person last picked (or you), with a marker per sharer; yours is blue.
- [ ] **S2.** Tap a row while on the street map: the camera moves to them and shows their name, time and place. Tapping a marker does the same.
- [ ] **S3.** Drag and pinch the map: it moves, the base sidebar doesn't open, and the list doesn't scroll.
- [ ] **S4.** **Globe** returns to the globe, which flies to the person last picked.
- [ ] **S5.** If the map is grey with only the Google logo, the key or its restrictions are wrong: logcat shows "Authorization failure" with the package and SHA-1 the SDK sent.
- [ ] **S6.** (Mac day) The street map renders on the iPhone; markers and the Globe button work.

## Not covered here

- Dimming after 60 minutes, which unit and widget tests cover. Optionally, check that a row older than an hour is dimmed.
- iPhone: the permission prompt text, Precise on and off, and Open in Maps opening Google Maps or Safari. This happens on the Mac day.
