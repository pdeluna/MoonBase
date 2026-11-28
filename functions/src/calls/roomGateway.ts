import type { RoomServiceClient } from "livekit-server-sdk";

export const ROOM_EMPTY_TIMEOUT_SECONDS = 60;
export const ROOM_DEPARTURE_TIMEOUT_SECONDS = 60;
export const ROOM_MAX_PARTICIPANTS = 8;

export interface RoomGateway {
  roomExists(roomName: string): Promise<boolean>;
  createRoom(roomName: string): Promise<void>;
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
}
