import { createPreparePunchHandler } from "./handler.ts";

Deno.serve(
  createPreparePunchHandler({
    getEnv: (key) => Deno.env.get(key),
    fetchImpl: fetch,
  }),
);
