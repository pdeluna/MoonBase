# Location sharing — decisions

Living log for the Location tab (branch `feature/location-sharing`, Dec 2026). Collection shape and rules: [`../FIRESTORE_SCHEMA.md`](../FIRESTORE_SCHEMA.md) → `bases/{baseId}/locations/{uid}`. Parked items and their un-park triggers: [`../FIRESTORE_UPDATE_TRIGGERS.md`](../FIRESTORE_UPDATE_TRIGGERS.md) #27–#34. Device checklist: [`LOCATION_DEVICE_TEST.md`](LOCATION_DEVICE_TEST.md).

## Shape

- **The doc existing is the opt-in.** On = write `locations/{uid}`, off = delete it. No sharing flag on the profile, in `memberSettings` or on the device, so nothing can disagree with Firestore. The toggle reads `LocationFeed.isSharing`.
- **Per base.** A member chooses per base; a share writes only to the selected base.
- **`capturedAt` is what's shown; `updatedAt` is for rules only.** A write queued offline (dual-stack hang) gets `updatedAt` when it reaches the server, so showing it would make an old location look fresh.
- **Foreground only.** Written when the member turns sharing on, pulls to refresh, or opens MoonBase / switches to this base. Never in the background. No `ACCESS_BACKGROUND_LOCATION`, no iOS "Always", no location background mode; `tool/validate_ios_readiness.dart` fails CI if iOS ever declares them.

## Product decisions

| ID | Decision |
|----|----------|
| D1 | **Place names, looked up offline.** Each row shows the nearest populated place within 50 km ("near Shibuya"), from a bundled GeoNames list, on the viewer's phone. No geocoding service sees anyone's coordinates (Android's geocoder would send them to Google). Town or district level, not streets. |
| D2 | Tab label **Location**, `Icons.location_on_outlined` / `Icons.location_on`, index 2 (Home, Chats, Location, Profile). `chatsHomeTab` stays 1. |
| D3 | Automatic refreshes at most once per **2 minutes** per base. Turning sharing on and pull-to-refresh skip the throttle. A failed attempt still counts, so a revoked permission can't cause a retry on every resume. |
| D4 | "approx." when `accuracyM > 100`. |
| D5 | OS location problems are typed failures and are the only ones that offer settings: services off → phone location settings; permanently denied → app settings; denied / no fix → Try again. A rules denial stays `PermissionDeniedFailure` with no settings button. |
| D6 | The **globe is the main view** (top three quarters of the tab). The list of sharers takes the bottom quarter and scrolls, and the switch floats on the globe. `flutter_earth_globe` 2.3.0 (pure Dart, MIT) with a bundled NASA Black Marble 2016 texture (3600×1800): no network requests, no API key, no iOS pod. It opens by flying in to you (or the newest sharer); tapping a row or a pin flies to that member. Every sharer's pin and label is always on; far-side pins are hidden until the globe turns to them. Flights end at region scale (`kGlobeFocusZoom`, about 2,000 km across): the texture blurs past that, and a bigger one would exceed some phones' 4096 px texture limit. |
| D7 | Rows and globe pins older than **60 minutes** are dimmed. |
| D8 | Sort: **you first**, then newest `capturedAt` first; ties by uid so the order never flickers. |
| D9 | **Street map: Google Maps SDK** (`google_maps_flutter`) behind a **Street** button on the globe. It opens on the member last picked (row, pin or marker), else you or the newest sharer, at street zoom; **Globe** switches back and flies to the same person. **Trade-off accepted (Dec 2026):** Google sees which areas the in-app street map loads, and Open in Maps already sends exact coordinates to Google. Offline street maps are parked (#35). |

## Engineering decisions

- **Auto-refresh is app-wide, not in the tab.** `HomeScreen` renders `pages[_tab]` (no `IndexedStack`), so a tab controller dies when you leave the tab. `LocationAutoRefreshHost` sits zero-size in `HomeScreen`'s `Stack` (like `CallNotificationPermissionGate`) and calls `LocationAutoRefresher` when the feed first arrives and on `resumed`.
- **Automatic refreshes never ask for permission** (`mayAskPermission: false`). Only a user action may show the OS prompt.
- **Writes are bounded.** Share and stop use `guardWithTimeout` (20 s), like chat edit and delete. A `NetworkTimeoutFailure` from a write means "saved on this phone", not lost.
- **A GPS timeout is never a network timeout.** `GeolocatorDeviceLocation` turns geolocator's exceptions and the fix time-limit `TimeoutException` into location failures inside its own `guard()`. Otherwise `mapException` would make it a `NetworkTimeoutFailure`, which the UI shows as "saved on this phone".
- **Fix:** high accuracy, 10 s limit, then the last-known fix only if it is at most 2 minutes old, keeping its own time.
- **Names load separately.** `listMembersForBase` is a one-shot read that can hang on dual-stack Wi-Fi while the feed is cached. Rows render from the feed straight away with "A base member", names fill in when members load, and only then are non-members' rows hidden.
- **Ports.** `DeviceLocation` returns `Either` (no second throwing port beside `MediaStorage`). `GeolocatorPlatform` is injected so tests never touch platform channels.
- **Globe panel.** `flutter_earth_globe` sizes its canvas from `MediaQuery.size`, assuming it fills the screen. In a panel that put the sphere half a screen down, out of view; the first device pass found it, because widget tests turn the globe off. `globePanelMediaQuery` gives the globe the panel's size, and the panel is clipped. The same helper sets a local `touchSlop: 4`: the base sidebar opens on any horizontal swipe (18 px slop) and the globe's drag needs 36 px, so the smaller slop lets swiping the globe turn it while swiping the list still opens the sidebar.
- **Globe flights.** Turning uses the package's animated `focusOnCoordinates`; zoom runs alongside on our own `AnimationController` through `setZoom`, because the package's zoom animation is private. `flyZoomAt` pulls back by up to 2 zoom levels halfway on far-side flights (`flyDip`), so a long flight reads as up, over and down.
- **Globe pins leave out "x ago"**, so the 30-second label tick doesn't re-create pins; only changed pins are removed and re-added.
- **Globe markers are widgets.** The package's own point is a flat disc scaled by globe radius / 150, so it grew into a blob as the globe zoomed in. It's made invisible; each sharer is a `GlobeMarker` (a map pin with the name above it) built through `labelBuilder`, which keeps a constant screen size and puts the pin's tip on the location. The marker's box is a fixed size because the package measures a label only once. Names show from zoom 1.5, plus the member last picked.
- **One selection, two views.** `locationGlobeFocusProvider` holds the member last picked. Row taps, globe pin taps and map marker taps set it; the globe flies and the street map moves its camera.
- **Street map gestures.** `EagerGestureRecognizer` makes the map claim every gesture that starts on it, so the base sidebar can't steal swipes. No my-location dot (it would need another permission prompt), no Maps toolbar.
- **Maps keys.** One per platform, created in Google Cloud (not the Firebase auto-created keys), restricted to MoonBase and to that platform's Maps SDK, and committed like the Firebase config. Release builds are signed with the debug key, so one Android SHA-1 covers both (trigger #36).
