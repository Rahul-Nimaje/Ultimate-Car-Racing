import { isCode } from "../race-lobby/parse.ts";

const APP = "com.example.ultimate_racing";

const text = (body: string, status = 200) =>
  new Response(body, {
    status,
    headers: {
      "Content-Type": "text/plain; charset=utf-8",
      "Cache-Control": "no-store",
    },
  });

/**
 * What a shared link opens: https://<ref>.supabase.co/functions/v1/race-invite/<code>.
 * Chat apps only make web addresses tappable, so this hands the code on to the app. It says nothing
 * about the room itself, because whoever opens it is not signed in here.
 */
export const invite = (req: Request): Response => {
  if (req.method !== "GET" && req.method !== "HEAD") {
    return text("Method not allowed", 405);
  }
  const url = new URL(req.url);
  const code = url.pathname.split("/").filter(Boolean).at(-1)?.toUpperCase();
  if (!isCode(code)) {
    return text("This race invitation is not valid. Ask for a new link.", 404);
  }
  const android = /android/i.test(req.headers.get("User-Agent") ?? "");
  if (android && !url.searchParams.has("stay")) {
    // Without the app, the browser comes back here for the words below.
    const host = req.headers.get("X-Forwarded-Host") ?? url.host;
    const proto = req.headers.get("X-Forwarded-Proto") ?? "https";
    const port = req.headers.get("X-Forwarded-Port");
    const place = host.includes(":") || !port || port === "443" || port === "80"
      ? host
      : `${host}:${port}`;
    const back = encodeURIComponent(
      `${proto}://${place}/functions/v1/race-invite/${code}?stay=1`,
    );
    return new Response(null, {
      status: 302,
      headers: {
        Location:
          `intent://join/${code}#Intent;scheme=ultimateracing;package=${APP};S.browser_fallback_url=${back};end`,
        "Cache-Control": "no-store",
      },
    });
  }
  return text(
    `You are invited to a race in Ultimate Street Racing!\n\n` +
      `Open this link on an Android phone that has the game,\n` +
      `or choose "Race friends" in the game and enter this code:\n\n` +
      `    ${code}\n`,
  );
};
