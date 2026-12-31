# Chat video — device acceptance checklist

Prove one short video per message on two phones (Android day + iOS Mac day).
Mark each row when observed. iOS-only rows are labeled **Mac day**.

## Record and pick

| # | Check | Android | Mac day |
|---|--------|---------|---------|
| 1 | Record from Camera (Video); recording stops at **30 s** (OS cap), send succeeds | | |
| 2 | Pick a short gallery clip (&lt; 30 s); send succeeds | | |
| 3 | Pick a gallery clip **over 30 s**; rejected with too-long copy, not uploaded | | |

## Staging and send

| # | Check | Android | Mac day |
|---|--------|---------|---------|
| 4 | Staged photos + pick a video → photos cleared, snack **"A video is sent on its own."**; reverse (video then photos) also snacks | | |
| 5 | Send a video: attach / send / Toybox lock while pending; bubble shows **"Sending video…"**, then syncs | | |
| 5a | Send one photo: ring at **0%** at once, label **"Sending… N%"**, then syncs | | |
| 5b | Send four photos: one ring, percent climbs across all four and never goes backwards | | |
| 5c | Send one 30-second video: **"Preparing video… N%"** then **"Sending video… N%"**; ring readable on the poster | | |
| 5d | Airplane mode partway through a media send, then retry: failed bubble; retry starts at **0%** | | |
| 5e | Cancel a video while preparing; cancel a video while sending | | |
| 5f | Cancel four photos halfway; orphaned uploads stay (no delete attempt) | | |
| 5g | Resend one cancelled message; discard one | | |
| 5h | Video cancel unlocks the composer | | |
| 5i | Cancel a photo, close the app fully, reopen that chat. The photo must not send | | |

## Playback and resilience

| # | Check | Android | Mac day |
|---|--------|---------|---------|
| 6 | Other phone opens the bubble → full-screen player, **no autoplay**, play/pause + scrub, close disposes cleanly | | |
| 7 | Airplane mode during send → failed bubble; retry after connectivity restores | | |
| 8 | Press **Home** during upload; return to app — pending/retry still correct | | |

## Calendar and iOS permissions

| # | Check | Android | Mac day |
|---|--------|---------|---------|
| 9 | Calendar memories include the video in that day's share | | |
| 10 | **Mac day:** first Camera (Video) / Video Library / record prompts show the updated purpose strings (camera mentions photo+video+call; library photo+video; mic call+video) | — | |

## Paged viewer

Android phone. The same screens are on the Mac build; this change adds no permission. The emulator is not the check.

| # | Check | Android | Mac day |
|---|--------|---------|---------|
| 11 | Chat: tap a photo. Swipe through that base's photos and videos in send order (attachments left to right). A video shows a play button and does not start. Swiping away pauses it. | | |
| 12 | Pinch a photo in. A sideways drag moves the photo and does not change the page. Zoom back out: the swipe changes the page. | | |
| 13 | Calendar, today: stories first, then that day's shares oldest first. Another day does not include today's stories. Videos are in the swipe set. | | |

## Save to the photo library

Android phone, then the same screens on the Mac build. The first save is the permission prompt. The emulator is not the check.

| # | Check | Android | Mac day |
|---|--------|---------|---------|
| 14 | Viewer: Save puts that photo in the gallery. A video saves too. | | |
| 15 | Calendar: Select, pick several including a video, Save. They land one at a time and the count reads **Saved N of M**. Cancel during the batch stops the rest; the count stays short of M. | | |
| 16 | The permission prompt appears on the first save of a batch and not on the next. **Mac day:** the prompt's purpose string is the add-only sentence (saves photos and videos you choose). | | |

## Links in a message

Android phone. No permission. The emulator is not the check.

| # | Check | Android | Mac day |
|---|--------|---------|---------|
| 17 | A message containing an https URL shows that URL underlined. Tapping it opens the external browser. The rest of the text is unchanged. A `javascript:` or `file:` string is not a link. | | |
