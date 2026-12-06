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
| D1 | No place names. The globe answers "which city", Open in Maps answers "which street". |
| D2 | Tab label **Location**, `Icons.location_on_outlined` / `Icons.location_on`, index 2 (Home, Chats, Location, Profile). `chatsHomeTab` stays 1. |
| D3 | Automatic refreshes at most once per **2 minutes** per base. Turning sharing on and pull-to-refresh skip the throttle. A failed attempt still counts, so a revoked permission can't cause a retry on every resume. |
| D4 | "approx." when `accuracyM > 100`. |
| D5 | OS location problems are typed failures and are the only ones that offer settings: services off → phone location settings; permanently denied → app settings; denied / no fix → Try again. A rules denial stays `PermissionDeniedFailure` with no settings button. |
| D6 | In-app **globe**: `flutter_earth_globe` 2.3.0 (pure Dart, MIT) with a bundled NASA Black Marble 2016 texture (3600×1800). No network requests, no API key, no iOS pod. Zoom stops around city level. |
| D7 | Rows and globe pins older than **60 minutes** are dimmed. |
| D8 | Sort: **you first**, then newest `capturedAt` first; ties by uid so the order never flickers. |

## Engineering decisions

- **Auto-refresh is app-wide, not in the tab.** `HomeScreen` renders `pages[_tab]` (no `IndexedStack`), so a tab controller dies when you leave the tab. `LocationAutoRefreshHost` sits zero-size in `HomeScreen`'s `Stack` (like `CallNotificationPermissionGate`) and calls `LocationAutoRefresher` when the feed first arrives and on `resumed`.
- **Automatic refreshes never ask for permission** (`mayAskPermission: false`). Only a user action may show the OS prompt.
- **Writes are bounded.** Share and stop use `guardWithTimeout` (20 s), like chat edit and delete. A `NetworkTimeoutFailure` from a write means "saved on this phone", not lost.
- **A GPS timeout is never a network timeout.** `GeolocatorDeviceLocation` turns geolocator's exceptions and the fix time-limit `TimeoutException` into location failures inside its own `guard()`. Otherwise `mapException` would make it a `NetworkTimeoutFailure`, which the UI shows as "saved on this phone".
- **Fix:** high accuracy, 10 s limit, then the last-known fix only if it is at most 2 minutes old, keeping its own time.
- **Names load separately.** `listMembersForBase` is a one-shot read that can hang on dual-stack Wi-Fi while the feed is cached. Rows render from the feed straight away with "A base member", names fill in when members load, and only then are non-members' rows hidden.
- **Ports.** `DeviceLocation` returns `Either` (no second throwing port beside `MediaStorage`). `GeolocatorPlatform` is injected so tests never touch platform channels.
- **Globe gestures.** The base sidebar opens on any horizontal swipe (18 px slop); the globe's drag needs 36 px. The globe gets a local `touchSlop: 4` so swiping the globe turns it and swiping the list still opens the sidebar.
- **Globe pins leave out "x ago"**, so the 30-second label tick doesn't re-create pins; only changed pins are removed and re-added.
