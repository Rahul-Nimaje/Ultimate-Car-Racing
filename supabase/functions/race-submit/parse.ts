import { isUuid, type Rpc } from "../_shared/handler.ts";

const isSplit = (v: unknown) =>
  Number.isInteger(v) && (v as number) > 0 && (v as number) < 2 ** 31;

export const parse = (b: Record<string, unknown>, player: string): Rpc | null =>
  isUuid(b.sessionId) && Array.isArray(b.splitsMs) &&
    b.splitsMs.length <= 500 && b.splitsMs.every(isSplit)
    ? {
      fn: "submit_race",
      args: { p_player: player, p_session: b.sessionId, p_splits: b.splitsMs },
    }
    : null;
