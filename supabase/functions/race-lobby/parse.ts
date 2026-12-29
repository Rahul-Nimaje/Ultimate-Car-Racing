import { isId, isUuid, type Rpc } from "../_shared/handler.ts";

/** Room codes, in either case; see new_lobby_code in the database. */
export const isCode = (v: unknown): v is string =>
  typeof v === "string" && /^[A-HJKMNP-Z2-9]{8}$/i.test(v);

export const parse = (
  b: Record<string, unknown>,
  player: string,
): Rpc | null => {
  if (
    b.action === "create" && isId(b.raceId) && Number.isInteger(b.maxPlayers)
  ) {
    return {
      fn: "create_lobby",
      args: { p_player: player, p_race: b.raceId, p_max: b.maxPlayers },
    };
  }
  if (b.action === "join" && isCode(b.code)) {
    return { fn: "join_lobby", args: { p_player: player, p_code: b.code } };
  }
  if ((b.action === "leave" || b.action === "start") && isUuid(b.lobbyId)) {
    return {
      fn: `${b.action}_lobby`,
      args: { p_player: player, p_lobby: b.lobbyId },
    };
  }
  return null;
};
