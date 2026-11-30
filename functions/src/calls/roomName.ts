// Prefix → scope type. Only base is implemented; later scopes add a prefix here.
const SCOPE_BY_PREFIX = {
  base: "base",
} as const;

export type ScopeType = (typeof SCOPE_BY_PREFIX)[keyof typeof SCOPE_BY_PREFIX];

export interface ParsedRoomName {
  scopeType: ScopeType;
  scopeId: string;
  callId: string;
}

export function buildRoomName(scopeType: ScopeType, scopeId: string, callId: string): string {
  const prefix = SCOPE_BY_PREFIX[scopeType];
  if (!isRoomSegment(scopeId) || !isRoomSegment(callId)) {
    throw new Error("room name segments must be non-empty and must not contain ':'");
  }
  return `${prefix}:${scopeId}:${callId}`;
}

// Returns null for any name this slice does not own, including a future
// conversation:{id}:{callId}. Unknown names are ignored by the webhook.
export function parseRoomName(roomName: string): ParsedRoomName | null {
  const parts = roomName.split(":");
  if (parts.length !== 3) return null;
  const [prefix, scopeId, callId] = parts;
  if (!(prefix in SCOPE_BY_PREFIX)) return null;
  if (!isRoomSegment(scopeId) || !isRoomSegment(callId)) return null;
  const scopeType = SCOPE_BY_PREFIX[prefix as keyof typeof SCOPE_BY_PREFIX];
  return { scopeType, scopeId, callId };
}

function isRoomSegment(value: string): boolean {
  return value.length > 0 && !value.includes(":");
}
