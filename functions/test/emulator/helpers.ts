import { initializeApp, getApps } from "firebase-admin/app";
import { getFirestore, type Firestore } from "firebase-admin/firestore";
import { AccessToken } from "livekit-server-sdk";
import type { RoomGateway } from "../../src/calls/roomGateway";

export const API_KEY = "test-key";
export const API_SECRET = "test-secret";
export const LIVEKIT_URL = "wss://moonbase.example.livekit.cloud";
export const PROJECT_ID = "demo-moonbase";

export function emulatorDb(): Firestore {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  if (!host) {
    throw new Error("FIRESTORE_EMULATOR_HOST is not set. Run via npm run test:emulator.");
  }
  if (getApps().length === 0) {
    initializeApp({ projectId: PROJECT_ID });
  }
  return getFirestore();
}

export async function clearFirestore(): Promise<void> {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  const response = await fetch(
    `http://${host}/emulator/v1/projects/${PROJECT_ID}/databases/(default)/documents`,
    { method: "DELETE" },
  );
  if (!response.ok) {
    throw new Error(`failed to clear Firestore emulator: ${response.status}`);
  }
}

export class FakeRooms implements RoomGateway {
  readonly existsChecks: string[] = [];
  readonly createCalls: string[] = [];
  readonly participantChecks: string[] = [];
  private readonly live = new Set<string>();
  private readonly identities = new Map<string, string[]>();

  constructor(initiallyLive: readonly string[] = []) {
    for (const name of initiallyLive) this.live.add(name);
  }

  setParticipants(roomName: string, identities: readonly string[]): void {
    this.identities.set(roomName, [...identities]);
  }

  async roomExists(roomName: string): Promise<boolean> {
    this.existsChecks.push(roomName);
    return this.live.has(roomName);
  }

  async createRoom(roomName: string): Promise<void> {
    this.createCalls.push(roomName);
    this.live.add(roomName);
  }

  async listParticipantIdentities(roomName: string): Promise<string[]> {
    this.participantChecks.push(roomName);
    return this.identities.get(roomName) ?? [];
  }
}

export function startTogether(parties: number): () => Promise<void> {
  let arrived = 0;
  let settle!: (err?: Error) => void;
  const gate = new Promise<void>((resolve, reject) => {
    const timer = setTimeout(
      () => reject(new Error("joins did not reach the transaction together")),
      20_000,
    );
    settle = (err?: Error) => {
      clearTimeout(timer);
      if (err) reject(err);
      else resolve();
    };
  });
  return async () => {
    arrived += 1;
    if (arrived >= parties) settle();
    await gate;
  };
}

export async function signBody(body: string, apiKey = API_KEY, apiSecret = API_SECRET): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(body));
  const sha256 = btoa(
    Array.from(new Uint8Array(digest), (byte) => String.fromCharCode(byte)).join(""),
  );
  const token = new AccessToken(apiKey, apiSecret, { ttl: 60 });
  token.sha256 = sha256;
  return token.toJwt();
}
