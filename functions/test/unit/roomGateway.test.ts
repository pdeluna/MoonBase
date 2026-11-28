import type { RoomServiceClient } from "livekit-server-sdk";
import {
  LivekitRoomGateway,
  ROOM_DEPARTURE_TIMEOUT_SECONDS,
  ROOM_EMPTY_TIMEOUT_SECONDS,
  ROOM_MAX_PARTICIPANTS,
} from "../../src/calls/roomGateway";

describe("LivekitRoomGateway", () => {
  test("listRooms decides existence and createRoom sets the call limits", async () => {
    const created: unknown[] = [];
    const client = {
      listRooms: async (names?: string[]) =>
        names?.includes("base:b:c") ? [{ name: "base:b:c" }] : [],
      createRoom: async (options: unknown) => {
        created.push(options);
        return { name: "base:b:c" };
      },
    } as unknown as RoomServiceClient;
    const gateway = new LivekitRoomGateway(client);

    await expect(gateway.roomExists("base:b:c")).resolves.toBe(true);
    await expect(gateway.roomExists("base:b:missing")).resolves.toBe(false);
    await gateway.createRoom("base:b:c");

    expect(created).toEqual([
      {
        name: "base:b:c",
        emptyTimeout: ROOM_EMPTY_TIMEOUT_SECONDS,
        departureTimeout: ROOM_DEPARTURE_TIMEOUT_SECONDS,
        maxParticipants: ROOM_MAX_PARTICIPANTS,
      },
    ]);
    expect(ROOM_EMPTY_TIMEOUT_SECONDS).toBe(60);
    expect(ROOM_DEPARTURE_TIMEOUT_SECONDS).toBe(60);
    expect(ROOM_MAX_PARTICIPANTS).toBe(8);
  });
});
