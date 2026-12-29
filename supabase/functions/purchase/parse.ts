import { isId, isUuid, type Rpc } from "../_shared/handler.ts";

export const parse = (
  b: Record<string, unknown>,
  player: string,
): Rpc | null => {
  if (b.kind === "car" && isId(b.carId)) {
    return { fn: "purchase_car", args: { p_player: player, p_car: b.carId } };
  }
  if (b.kind === "upgrade" && isUuid(b.playerCarId) && isId(b.upgradeId)) {
    return {
      fn: "purchase_upgrade",
      args: {
        p_player: player,
        p_player_car: b.playerCarId,
        p_upgrade: b.upgradeId,
      },
    };
  }
  return null;
};
