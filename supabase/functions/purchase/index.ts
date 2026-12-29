import { gameHandler } from "../_shared/handler.ts";
import { parse } from "./parse.ts";

Deno.serve(gameHandler(parse));
