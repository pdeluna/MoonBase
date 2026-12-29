# Chat games — decisions

Living log for the chat games (coin, dice, pick). Stored shape: [`../FIRESTORE_SCHEMA.md`](../FIRESTORE_SCHEMA.md).

## Dice

| # | Decision |
|---|----------|
| D1 | The stored result is the only truth. The throw is computed first from the message id, count and sides; then a rotation of the die's real numbering puts the stored value on top. |
| D2 | **Physics for 1 to 5 dice** (`kPhysicsMaxDice`), at most 6 tries (`kPhysicsTries`). **Light roll for 6 or more**, and whenever no try settles. Revisit if 5 dice feel slow on a phone; then lower `kPhysicsMaxDice`. |
| D3 | Felt tray, one throw style and one 27° camera. No settings for these. |
| D4 | **Parked — sound and haptics.** Un-park when the family asks for them. |
