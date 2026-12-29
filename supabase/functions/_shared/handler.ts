import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";

export const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });

export const isUuid = (v: unknown): v is string =>
  typeof v === "string" &&
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v);

/** Slug ids used by the catalogue tables. */
export const isId = (v: unknown): v is string =>
  typeof v === "string" && /^[a-z0-9_]{1,40}$/.test(v);

export interface Rpc {
  fn: string;
  args: Record<string, unknown>;
}

/** The caller is always the verified token's user, never an id from the body. */
export type Authenticate = (token: string) => Promise<string | null>;
export type RunRpc = (rpc: Rpc) => Promise<{
  data: unknown;
  error: { code?: string; message: string } | null;
}>;

let admin: SupabaseClient | undefined;
const client = () =>
  admin ??= createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );

const authenticate: Authenticate = async (token) => {
  const { data, error } = await client().auth.getUser(token);
  return error ? null : data.user.id;
};
const runRpc: RunRpc = async ({ fn, args }) => await client().rpc(fn, args);

/** Builds a POST handler: `parse` maps the body to an RPC, or null when invalid. */
export const gameHandler = (
  parse: (body: Record<string, unknown>, player: string) => Rpc | null,
  deps = { authenticate, runRpc },
) =>
async (req: Request): Promise<Response> => {
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);

  const token = req.headers.get("Authorization")?.replace(/^Bearer /i, "");
  const player = token ? await deps.authenticate(token) : null;
  if (!player) return json({ error: "UNAUTHORIZED" }, 401);

  const body = await req.json().catch(() => null);
  const rpc = body && typeof body === "object" ? parse(body, player) : null;
  if (!rpc) return json({ error: "BAD_REQUEST" }, 400);

  const { data, error } = await deps.runRpc(rpc);
  if (!error) return json(data);
  // P0001 is a rule we raised on purpose; anything else is a fault and stays private.
  if (error.code === "P0001") {
    return json(
      { error: error.message },
      error.message === "RATE_LIMITED" ? 429 : 409,
    );
  }
  console.error(rpc.fn, error);
  return json({ error: "INTERNAL" }, 500);
};
