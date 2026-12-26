import { createRecordPunchHandler } from "./handler.ts";

Deno.serve(
  createRecordPunchHandler({
    getEnv: (key) => Deno.env.get(key),
    fetchImpl: fetch,
  }),
);
