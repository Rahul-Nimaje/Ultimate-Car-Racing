import type { Rpc } from "../_shared/handler.ts";

/** Only ever the caller's own account; the word guards against calls by accident. */
export const parse = (b: Record<string, unknown>, player: string): Rpc | null =>
  b.confirm === "DELETE"
    ? { fn: "delete_player", args: { p_player: player } }
    : null;
