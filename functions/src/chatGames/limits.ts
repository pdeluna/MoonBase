// Chat-game limits.
// MIRRORED in lib/features/chat/domain/game_limits.dart and the chat-games
// helpers in firestore.rules. Change all three together; the shared cases in
// fixtures/chat_game_cases.json catch drift.
export const MAX_PROMPT_LENGTH = 100;
export const MIN_DICE = 1;
export const MAX_DICE = 10;
export const ALLOWED_SIDES: readonly number[] = [4, 6, 8, 10, 12, 20];
export const MIN_OPTIONS = 2;
export const MAX_OPTIONS = 12;
export const MAX_OPTION_LENGTH = 50;
