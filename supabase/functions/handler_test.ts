import { assertEquals } from "jsr:@std/assert@1";
import { parse as remove } from "./account-delete/parse.ts";
import { gameHandler, type Rpc } from "./_shared/handler.ts";
import { parse as purchase } from "./purchase/parse.ts";
import { invite } from "./race-invite/invite.ts";
import { parse as lobby } from "./race-lobby/parse.ts";
import { parse as submit } from "./race-submit/parse.ts";

const uuid = "00000000-0000-4000-8000-000000000001";
const post = (body: string, token = "good") =>
  new Request("http://x", {
    method: "POST",
    body,
    headers: { Authorization: `Bearer ${token}` },
  });

function setup(error: { code?: string; message: string } | null = null) {
  const calls: Rpc[] = [];
  const deps = {
    authenticate: (t: string) => Promise.resolve(t === "good" ? "me" : null),
    runRpc: (r: Rpc) => {
      calls.push(r);
      return Promise.resolve({ data: { ok: true }, error });
    },
  };
  return { calls, handler: gameHandler(submit, deps) };
}

Deno.test("rejects bad tokens before touching the database", async () => {
  const { calls, handler } = setup();
  assertEquals((await handler(post("{}", "bad"))).status, 401);
  assertEquals(calls.length, 0);
});

Deno.test("rejects malformed bodies", async () => {
  const { calls, handler } = setup();
  for (
    const body of [
      "nope",
      "null",
      "{}",
      JSON.stringify({ sessionId: uuid, splitsMs: [1.5] }),
      JSON.stringify({ sessionId: uuid, splitsMs: ["1"] }),
    ]
  ) assertEquals((await handler(post(body))).status, 400);
  assertEquals(calls.length, 0);
});

Deno.test("player comes from the token, not the body", async () => {
  const { calls, handler } = setup();
  const body = { sessionId: uuid, splitsMs: [1, 2], p_player: "other" };
  assertEquals((await handler(post(JSON.stringify(body)))).status, 200);
  assertEquals(calls[0].args.p_player, "me");
});

Deno.test("maps rule errors and hides internal ones", async () => {
  const body = JSON.stringify({ sessionId: uuid, splitsMs: [1] });
  const rule = await setup({ code: "P0001", message: "RATE_LIMITED" })
    .handler(post(body));
  assertEquals([rule.status, await rule.json()], [429, {
    error: "RATE_LIMITED",
  }]);
  const fault = await setup({ code: "42P01", message: "secret table" })
    .handler(post(body));
  assertEquals([fault.status, await fault.json()], [500, {
    error: "INTERNAL",
  }]);
});

Deno.test("purchase requires a complete, known kind", () => {
  assertEquals(
    purchase({ kind: "car", carId: "kaido_rs" }, "me")?.fn,
    "purchase_car",
  );
  assertEquals(purchase({ kind: "coins", carId: "kaido_rs" }, "me"), null);
  assertEquals(
    purchase({ kind: "upgrade", upgradeId: "engine_1" }, "me"),
    null,
  );
});

Deno.test("rooms accept known actions with complete arguments", () => {
  const fn = (b: Record<string, unknown>) => lobby(b, "me")?.fn;
  assertEquals(
    fn({ action: "create", raceId: "harbor_loop", maxPlayers: 4 }),
    "create_lobby",
  );
  assertEquals(fn({ action: "join", code: "abcd2345" }), "join_lobby");
  assertEquals(fn({ action: "start", lobbyId: uuid }), "start_lobby");
  assertEquals(fn({ action: "leave", lobbyId: uuid }), "leave_lobby");
  for (
    const bad of [
      { action: "create", raceId: "harbor_loop", maxPlayers: "4" },
      { action: "create", raceId: "harbor_loop", maxPlayers: 2.5 },
      { action: "join", code: "ABCD234" },
      { action: "join", code: "ABCD234O" },
      { action: "start", lobbyId: "1" },
      { action: "drop", lobbyId: uuid },
    ]
  ) assertEquals(fn(bad), undefined);
});

Deno.test("invitations open the app on Android and explain themselves elsewhere", async () => {
  const open = (path: string, agent: string, headers = {}) =>
    invite(
      new Request(`https://x.supabase.co/race-invite/${path}`, {
        headers: { "User-Agent": agent, ...headers },
      }),
    );
  const phone = open("abcd2345", "Mozilla/5.0 (Linux; Android 14)");
  assertEquals(phone.status, 302);
  const to = phone.headers.get("Location")!;
  assertEquals(
    to.startsWith("intent://join/ABCD2345#Intent;scheme=ultimateracing;"),
    true,
  );
  assertEquals(
    to.includes(
      encodeURIComponent(
        "https://x.supabase.co/functions/v1/race-invite/ABCD2345?stay=1",
      ),
    ),
    true,
  );
  const missing = open("ABCD2345?stay=1", "Android");
  assertEquals(missing.status, 200);
  assertEquals((await missing.text()).includes("ABCD2345"), true);
  assertEquals(open("ABCD2345", "iPhone").status, 200);
  assertEquals(open("%3Cscript%3E", "Android").status, 404);
  assertEquals(open("", "Android").status, 404);
});

Deno.test("an account is only deleted by its owner, and on purpose", () => {
  assertEquals(remove({}, "me"), null);
  assertEquals(remove({ confirm: true }, "me"), null);
  assertEquals(remove({ confirm: "DELETE", p_player: "other" }, "me"), {
    fn: "delete_player",
    args: { p_player: "me" },
  });
});
