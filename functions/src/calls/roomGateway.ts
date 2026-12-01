import { TwirpError, type RoomServiceClient } from "livekit-server-sdk";

export const ROOM_EMPTY_TIMEOUT_SECONDS = 60;
export const ROOM_DEPARTURE_TIMEOUT_SECONDS = 60;
export const ROOM_MAX_PARTICIPANTS = 8;

export interface RoomGateway {
  roomExists(roomName: string): Promise<boolean>;
  createRoom(roomName: string): Promise<void>;
  listParticipantIdentities(roomName: string): Promise<string[]>;
}

// createRoom on an existing name returns that room. No existence check first.
export class LivekitRoomGateway implements RoomGateway {
  constructor(private readonly client: RoomServiceClient) {}

  async roomExists(roomName: string): Promise<boolean> {
    const rooms = await this.client.listRooms([roomName]);
    return rooms.some((room) => room.name === roomName);
  }

  async createRoom(roomName: string): Promise<void> {
    await this.client.createRoom({
      name: roomName,
      emptyTimeout: ROOM_EMPTY_TIMEOUT_SECONDS,
      departureTimeout: ROOM_DEPARTURE_TIMEOUT_SECONDS,
      maxParticipants: ROOM_MAX_PARTICIPANTS,
    });
  }

  // A missing room is an empty call: the caller is not in it. Any other
  // LiveKit error still propagates.
  async listParticipantIdentities(roomName: string): Promise<string[]> {
    try {
      const participants = await this.client.listParticipants(roomName);
      const identities: string[] = [];
      for (const participant of participants) {
        if (participant.identity.length > 0) identities.push(participant.identity);
      }
      return identities;
    } catch (error) {
      if (error instanceof TwirpError && error.code === "not_found") return [];
      throw error;
    }
  }
}
