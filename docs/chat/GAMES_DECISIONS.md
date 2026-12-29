# Chat games — decisions

Living log for the chat games (coin, dice, pick). Stored shape: [`../FIRESTORE_SCHEMA.md`](../FIRESTORE_SCHEMA.md).

## Dice

| # | Decision |
|---|----------|
| D1 | The stored result is the only truth. The throw is computed first from the message id, count and sides; then a rotation of the die's real numbering puts the stored value on top. |
| D2 | **Physics up to 5 dice for d4, d6 and d8, and up to 3 for d10, d12 and d20** (`usesPhysics`), at most 6 tries (`kPhysicsTries`). Five of the bigger dice jam together and rarely settle. **Light roll for everything else**, with no wait, and whenever no try settles. The stage waits at most **500 ms** for physics, then uses the light roll. |
| D3 | Felt tray, one throw style and one 27° camera. No settings for these. |
| D4 | **No blur in per-frame drawing.** Shadows and the tray rim are layered plain fills and strokes, and each die's faces are one `drawVertices` call. Night sky draws no stars above 5 dice. |
| D5 | **Parked — sound and haptics.** Un-park when the family asks for them. |
| D6 | **Dice colour is per phone.** Picked in the Toybox dice panel and saved in SharedPreferences (`chat.diceColour`). This phone draws every die in it, including other members' rolls. Moonstone when missing or unknown. |
| D7 | **Parked — my colour on everyone's phone.** Un-park when the family asks for it. |
| D8 | **Parked: coin and wheel graphics to match the dice.** Un-park after the deferred device checks pass. |
