# Video device test

Setup: two Android phones in the same base, ideally from different makers.
Deploy the `joinCall` token that allows `CAMERA` first. App builds that
include V3 (video tiles and camera controls).

| # | Do this | Pass when |
|---|---------|-----------|
| 1 | Join a call | Both cameras start off with avatar tiles; audio, mute and speaker work exactly as before |
| 2 | A taps Camera for the first time and allows it | A sees themselves mirrored; within a few seconds B sees A, not mirrored |
| 3 | On B, revoke camera permission in Android settings, rejoin, tap Camera, deny | A snackbar with "Open settings" opens the app's settings; the call carries on with audio |
| 4 | A taps flip, then flips back | Back camera shows unmirrored; front is mirrored again; B sees each switch |
| 5 | A turns Camera off | B's tile for A goes back to the avatar |
| 6 | Both cameras on | Two video tiles each way; a third phone, if available, fills the 2×2 grid |
| 7 | A presses Home with the camera on, waits 10 s, returns | B sees A's tile go to the avatar while audio continues; A's camera comes back on by itself |
| 8 | A goes back to the chat during the call, presses Home, returns | Same as 7 (the pauser is app-wide) |
| 9 | A switches Wi-Fi off and on mid-call with the camera on | The reconnecting state shows, the video resumes, and nothing crashes |
| 10 | A on mobile data with the camera on for 2 minutes | The video stays watchable; note data usage in Android settings |
| 11 | A leaves with the camera on | Android's green camera dot disappears at once; A's tile leaves B's screen |
| 12 | Ring B and answer from the lock screen | B joins with the camera off; ringing works as before |
| 13 | A turns the camera on, leaves, and taps Join again within 2 s. Repeat three times | Every rejoin connects within a few seconds, with the camera off and audio both ways. The green camera dot goes off at each leave |
| 14 | A leaves with the camera on, rejoins, and turns the camera on | B sees A's video again; A's own tile shows the camera |
| 15 | With the camera on, A presses Home and reopens MoonBase straight away. Repeat three times | A's camera is on again every time |
| 16 | A turns the camera on; B stays camera-off | On B's phone A fills the stage; on A's phone A fills the stage too (nobody else has video). B appears only as a small avatar at the top |
| 17 | Both cameras on | Each phone's stage shows the other person; your own video is in the strip. Tapping your own tile swaps them |
| 18 | The person on your stage turns their camera off, then on | Your stage falls back, then returns to them |
| 19 | Grid toggle with two cameras on, then with three or four people (mixed camera and audio) | Grid shows only video people as equal tiles that fill the screen (two split top and bottom); audio-only people stay small avatars above; tapping a tile returns to stage view with that person |
| 20 | Control bar | Mute, speaker, camera, flip (only with the camera on), ring and leave all work |
| 21 | Stage view with video | The staged person fills the whole screen edge to edge; the timer, strip and controls float over it and stay readable on bright and dark video. Tapping the video hides and shows them |

iOS checks are pending the Mac day.
