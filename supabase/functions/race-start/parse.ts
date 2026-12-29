import { isId, type Rpc } from "../_shared/handler.ts";

export const parse = (b: Record<string, unknown>, player: string): Rpc | null =>
  isId(b.raceId)
    ? { fn: "start_race", args: { p_player: player, p_race: b.raceId } }
    : null;
