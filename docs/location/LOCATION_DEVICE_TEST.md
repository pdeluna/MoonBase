# Location sharing: two-device test

Two physical Android phones, **A** and **B**, signed in as different members of one base (the emulator isn't used for network-sensitive tests). The iPhone pass happens on the Mac day. The Part 1 rules must be deployed first.

Tick each line, and note the build and the date.

## Basics

- [ ] **L1.** The bottom bar reads Home, Chats, Location, Profile. Opening a call notification still lands on Chats.
- [ ] **L2.** A turns the switch on. The dialog names the base. A taps Share, the phone asks for location, and A picks Precise and While using the app. A's row appears as "You, last updated just now" on A, and as A's nickname on B within a few seconds.
- [ ] **L3.** B taps Open in Maps on A's row. Google Maps opens with a pin at A, and the link holds only coordinates.
- [ ] **L4.** A turns the switch off, with no dialog. A's row disappears on A at once and on B within seconds. The Firestore console shows `bases/{baseId}/locations/{A's uid}` gone.

## Permissions

- [ ] **L5.** On a fresh permission state, A picks Approximate in the OS prompt. A's row shows "approx." on both phones.
- [ ] **L6.** A denies the prompt. A snackbar shows "MoonBase needs location access…" with Try again. A denies again, so it's permanently denied: the snackbar shows Open settings, which opens MoonBase's app settings.
- [ ] **L7.** A turns location off in quick settings, then tries to share. The snackbar says location is off, with Open settings, which opens the phone's location settings.
- [ ] **L8.** A is sharing. A revokes MoonBase's location permission in Settings, then reopens MoonBase. **No permission dialog appears.** The automatic refresh fails quietly, and A's row keeps aging on B.

## Automatic refresh

- [ ] **L9.** A is sharing, not live. A sends MoonBase to the background for more than 10 minutes, moves a little, and reopens it. On B, A's row resets to "last updated just now".
- [ ] **L10.** A reopens MoonBase again within 10 minutes. On B, A's time keeps aging, because there was no new write. A fresh last-known fix (under 2 minutes old) is what gets posted; GPS does not have to start.
- [ ] **L11.** A shares in base X only, then switches to base Y. Nothing is written in Y (check the console).
- [ ] **L12.** A force-quits MoonBase while sharing but not live. On B, A's row keeps aging and never updates.

## Live location

Debug installs (`flutter run`, or a debug APK) use the **release timings** unless Profile → Developer → Short live-location test is on. That toggle is off until set, and it is not in a release build. With it on, Live turns off after **3 minutes** still. Android checks are on a physical phone. The iPhone checks wait for the Mac build. The emulator is not used for these.

- [ ] **L27.** A debug install. Profile has a Developer section at the bottom; a release build does not. Short live-location test is off. With it off, Live uses the release timings. Turn it on, then start Live: the subtitle says it turns off after 3 minutes still and updates every minute. Standing still, it turns off after about 3 minutes with "No movement for 3 minutes". Keep moving for about 10 minutes and it stops with "10-minute limit reached" even though you moved. Turning the toggle off while a session is running does not change that session.
- [ ] **L15.** Sharing is off. The control is Off · Sharing · Live, and the line under it reads "Not sharing in <base>". Choosing Sharing asks first; Cancel leaves it off. Choosing Live asks the same way, then goes live. The line under Sharing reads "Updates when you open MoonBase". The line under Live reads "Every 10 min · turns off after 2 h still". The ⓘ sheet has the longer explanation. The notification reads "Sharing live location with <base>" / "Turns off after 2 hours without moving" and has Stop. Tapping the notification opens the Location tab. B's row has a Live badge and "updated just now", not a clock.
- [ ] **L16.** With Short live-location test on, A turns Live location on and waits about 3 minutes without moving and without tapping Stop. The ongoing notification goes away. Android posts once: "Live location turned off" / "No movement for 3 minutes". Tapping it opens the Location tab. iOS has no equivalent one-shot notification. B drops the Live badge. The location row is still there.
- [ ] **L17.** A taps Stop on the notification. The notification goes away, and Android does **not** post "Live location turned off". B drops the Live badge within a few seconds. A's location row remains.
- [ ] **L18.** A turns Live location off from the switch. Same result as L17, including no "Live location turned off" notice.
- [ ] **L19.** A turns sharing off while live. The row disappears on B, and the notification is gone. No "Live location turned off" notice.
- [ ] **L20.** A is live, then signs out. The notification is gone. After signing back in, Live location is off and B has no Live badge. No "Live location turned off" notice.
- [ ] **L21.** A is live, then leaves the base. The notification is gone and the location doc is gone. No "Live location turned off" notice.
- [ ] **L22.** A turns on airplane mode, then taps Stop. Within about 20 seconds A sees "Saved on this phone…". The notification is already gone. A reconnects, and B drops the Live badge. No "Live location turned off" notice.
- [ ] **L23.** (Mac day) The iPhone asks with the updated while-in-use sentence, shows the background location indicator while live, and does not ask for Always. Both the liveUntil timer and the flush timer may not run while iOS has suspended the app. After a move, lock the phone and note whether B gets the new point and the extended deadline only after MoonBase is opened again. With Short live-location test on, live location stops after about 3 minutes still. There is no "Live location turned off" notification; the blue indicator just disappears.
- [ ] **L24.** A turns Live location on, swipes MoonBase away, then reopens it. Live location is off, the switch is off, and B drops the Live badge. The location row is still there. No "Live location turned off" notice.
- [ ] **L30.** A is live. A rough cell-tower fix (accuracy over 500 m) does not jump the pin on B, does not reset the 2 hour window, and does not refresh B's "updated" time.
- [ ] **L31.** A taps "📣 Ping members" (tooltip "Ask sharing members to update their location"). A snackbar says "Pinged N members", the button becomes "📣 N min" and stays disabled for about 5½ minutes, and a second tap does nothing. B, who is sharing and has chat muted, gets "<A> asked where everyone is. Tap to update." Tapping it opens Location and B's row time refreshes. C, who is not sharing, gets nothing. D is on Live with MoonBase open: D's row refreshes without D tapping, and D still gets the same push. E swiped Live away: E gets the push, and tapping it refreshes E.
- [ ] **L28.** A is live. Pacing in one room does not extend the window. A walks a couple of blocks (more than about 250 m) and then stands still. B gets that new point within about 10 minutes, and the Live badge stays. With the short toggle, the same walk shows up within about a minute.
- [ ] **L26.** Sharing is on and location permission is already granted. A turns Live location on. The switch stays on, and B shows the Live badge and "updated just now". The notification is visible and silent. If the write fails, A sees the failure on the Location tab and the switch stays off.
- [ ] **L29.** On a phone that already had the old live notification, turn Live on again. The notice shows (the previous channel was too quiet to see). Deny notifications for MoonBase, then turn Live on: it stays on, and the Location tab says the notice won't show.
- [ ] **L25.** A **release** build on two physical phones. A turns Live location on, locks the screen, and walks for 15–20 minutes. B gets an update about every 10 minutes (at least one new point), and A's notification stays up the whole time. A stops it from the notification afterwards. The 2-hour stillness stop is L16 with the release copy ("No movement for 2 hours"). The 12-hour cap is L27's "10-minute limit reached" on a debug build with the toggle on.

## Bad networks

- [ ] **L13.** A turns on airplane mode and turns the switch off. Within about 20 s, A sees "Saved on this phone. It'll sync when you're back online." A's row is gone on A; B still shows it. A reconnects, and the row disappears on B.
- [ ] **L14.** On the dual-stack home Wi-Fi, open the Location tab. If Firestore hangs, the list still shows from cache under "Showing locations saved on this device." It works normally on mobile data.

## Globe

- [ ] **G1.** The globe fills the top three quarters of the Location tab: Earth on a starfield, in daylight where the sun is up and dark with city lights where it's night, with a pin for every sharer. On opening, it flies in to you (or to the newest sharer if you aren't sharing) and ends at region scale.
- [ ] **G2.** Tapping a row flies the globe to that member: it turns and zooms together, pulling back halfway on long flights (for example Winnipeg to Manila). Tapping a pin does the same.
- [ ] **G3.** Each city with sharers has one pin with a name label, on without tapping. Pins on the far side of the Earth are hidden until the globe turns to them.
- [ ] **G4.** Drag turns the globe and pinch zooms. **A horizontal swipe on the globe turns it and doesn't open the base sidebar.** A swipe on the list still opens the sidebar.
- [ ] **G5.** The list keeps to the bottom quarter and scrolls when there are more sharers than fit. Pull-to-refresh still works on it. The switch floats at the top of the globe.
- [ ] **G6.** Your pin, or your city's pin, is blue. A pin is faint only when every location on it is older than an hour.
- [ ] **G7.** In airplane mode, the globe still renders fully; it uses no network.
- [ ] **G8.** On the older phone, flights look smooth and opening the tab doesn't stutter for long. Leaving the tab stops all globe work.
- [ ] **G9.** Each pin's tip sits on the location of its first sharer, and the pin keeps the same size at every zoom. Zoomed all the way out, names are hidden (except the pin last picked); pinch in and names appear from about country scale. Tapping a pin flies to it.
- [ ] **G10.** Each row shows "near ..." with a sensible town or district next to the name. In airplane mode, place names still show; the lookup uses no network.
- [ ] **G11.** The day/night line matches reality. In the early morning in Winnipeg, Winnipeg and the Great Lakes are dark and daylight is over the Atlantic and Europe; in Manila and Tokyo it's evening and dark. Near sunset (about 4:30 pm in Winnipeg in December), Winnipeg is in the twilight band. Over an hour or two the line moves west.
- [ ] **G12.** Thin white country lines everywhere. From about country scale, fainter province and state lines in Canada, the US, Japan and the Philippines. There are none zoomed all the way out, and none in other countries.
- [ ] **G13.** City names appear as you zoom in: the biggest first (Tokyo, Manila, New York, Toronto at country scale), smaller ones further in. No two names overlap. Each sits beside a small dot, some on the left. Every Canadian province and territory shows at least one city by zoom 4 (Charlottetown only at zoom 4).
- [ ] **G14.** A city under a sharer's pin keeps its name, beside the pin's tip, and loses its dot. For example, Winnipeg under your own pin from about country scale. A drag that starts on a city name still turns the globe.
- [ ] **G15.** Pins stand out on the day side too, over ocean and cloud.
- [ ] **G16.** On the older phone, opening the tab and flights are as smooth as before the day texture. Switching tabs a few times doesn't crash it.
- [ ] **G17.** Zoomed all the way in (zoom 4), pins and city dots sit on their city lights and coastlines, not up and to the left of them. Check Manila, Tokyo and Winnipeg.
- [ ] **G18.** Share from both phones in Winnipeg. Each globe shows one pin, "You +1", and each list shows two rows; tapping either row flies to that pin. Street shows two markers, each at its own spot. A sharer more than 50 km away gets their own pin.

## Street map

- [ ] **S1.** With sharers, a **Street** button sits at the bottom right of the globe. It opens a Google street map on the person last picked (or you), with a marker per sharer; yours is blue.
- [ ] **S2.** Tap a row while on the street map: the camera moves to them and shows their name, time and place. Tapping a marker does the same.
- [ ] **S3.** Drag and pinch the map: it moves, the base sidebar doesn't open, and the list doesn't scroll.
- [ ] **S4.** **Globe** returns to the globe, which flies to the person last picked.
- [ ] **S5.** If the map is grey with only the Google logo, the key or its restrictions are wrong: logcat shows "Authorization failure" with the package and SHA-1 the SDK sent.
- [ ] **S6.** (Mac day) The street map renders on the iPhone; markers and the Globe button work.
- [ ] **S7.** Sharing off. **📍** (tooltip "Send my location to chat") asks "Send your location to \<base>?" Cancel does nothing. Send posts a card. The other phone's push body is the pin text. **Show on map** opens the street map on that point, not on someone's current pin. A rough fix says "approx." The card has no Edit.

## Not covered here

- Dimming after 60 minutes, which unit and widget tests cover. Optionally, check that a row older than an hour is dimmed.
- iPhone: the permission prompt text, Precise on and off, Open in Maps opening Google Maps or Safari, and the globe on Metal (G1, G11, G13, G17, G18; the package's shader hasn't run on an iPhone yet). This happens on the Mac day.
