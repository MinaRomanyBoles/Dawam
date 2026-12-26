import test from "node:test";
import assert from "node:assert/strict";

import { createPreparePunchHandler } from "./prepare-punch/handler.ts";
import { createRecordPunchHandler } from "./record-punch/handler.ts";

const env = (key: string) =>
  key === "SUPABASE_URL"
    ? "http://127.0.0.1:54321"
    : key === "SUPABASE_SERVICE_ROLE_KEY"
      ? "test-service-key"
      : undefined;

test("prepare-punch replay preserves branch_name and full receipt contract", async () => {
  const rpcBody = {
    ok: true,
    replay: true,
    accepted: true,
    request_id: "11111111-1111-1111-1111-111111111111",
    punch_id: "22222222-2222-2222-2222-222222222222",
    action: "IN",
    occurred_at: "2026-12-26T08:00:00Z",
    employee_code: "000001",
    branch_name: "Cairo HQ",
  };

  let calledUrl = "";
  const handler = createPreparePunchHandler({
    getEnv: env,
    fetchImpl: async (input) => {
      calledUrl = String(input);
      return new Response(JSON.stringify(rpcBody), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    },
  });

  const res = await handler(
    new Request("http://local/prepare-punch", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        request_id: rpcBody.request_id,
        employee_code: "000001",
        pin: "123456",
        action: "IN",
      }),
    }),
  );

  assert.equal(res.status, 200);
  assert.match(calledUrl, /\/rpc\/employee_prepare_punch$/);
  const body = await res.json();
  assert.equal(body.branch_name, "Cairo HQ");
  assert.deepEqual(body.receipt, {
    request_id: rpcBody.request_id,
    punch_id: rpcBody.punch_id,
    action: "IN",
    occurred_at: "2026-12-26T08:00:00Z",
    employee_code: "000001",
    branch_name: "Cairo HQ",
  });
});

test("prepare-punch recover routes to employee_recover_punch and preserves branch_name", async () => {
  const rpcBody = {
    ok: true,
    replay: true,
    accepted: true,
    request_id: "33333333-3333-3333-3333-333333333333",
    punch_id: "44444444-4444-4444-4444-444444444444",
    action: "OUT",
    occurred_at: "2026-12-26T15:30:00Z",
    employee_code: "000002",
    branch_name: "Alexandria Branch",
    receipt: {
      request_id: "33333333-3333-3333-3333-333333333333",
      punch_id: "44444444-4444-4444-4444-444444444444",
      action: "OUT",
      occurred_at: "2026-12-26T15:30:00Z",
      employee_code: "000002",
      branch_name: "Alexandria Branch",
    },
  };

  let calledUrl = "";
  const handler = createPreparePunchHandler({
    getEnv: env,
    fetchImpl: async (input) => {
      calledUrl = String(input);
      return new Response(JSON.stringify(rpcBody), { status: 200 });
    },
  });

  const res = await handler(
    new Request("http://local/prepare-punch", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        request_id: rpcBody.request_id,
        employee_code: "000002",
        pin: "123456",
        action: "OUT",
        recover: true,
      }),
    }),
  );

  assert.equal(res.status, 200);
  assert.match(calledUrl, /\/rpc\/employee_recover_punch$/);
  const body = await res.json();
  assert.equal(body.branch_name, "Alexandria Branch");
  assert.equal(body.receipt.branch_name, "Alexandria Branch");
  assert.equal(body.receipt.employee_code, "000002");
});

test("record-punch first accept and replay preserve branch_name and receipt", async () => {
  const rpcBody = {
    ok: true,
    accepted: true,
    replay: true,
    request_id: "55555555-5555-5555-5555-555555555555",
    punch_id: "66666666-6666-6666-6666-666666666666",
    action: "IN",
    occurred_at: "2026-12-26T09:00:00Z",
    employee_code: "000003",
    branch_name: "Giza Branch",
  };

  const handler = createRecordPunchHandler({
    getEnv: env,
    fetchImpl: async () => new Response(JSON.stringify(rpcBody), { status: 200 }),
  });

  const res = await handler(
    new Request("http://local/record-punch", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        request_id: rpcBody.request_id,
        challenge: "abc123",
      }),
    }),
  );

  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.branch_name, "Giza Branch");
  assert.deepEqual(body.receipt, {
    request_id: rpcBody.request_id,
    punch_id: rpcBody.punch_id,
    action: "IN",
    occurred_at: "2026-12-26T09:00:00Z",
    employee_code: "000003",
    branch_name: "Giza Branch",
  });
});

test("record-punch returns 503 unknown_outcome on RPC transport failure", async () => {
  const handler = createRecordPunchHandler({
    getEnv: env,
    fetchImpl: async () => {
      throw new Error("socket closed");
    },
  });

  const res = await handler(
    new Request("http://local/record-punch", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        request_id: "77777777-7777-7777-7777-777777777777",
        challenge: "abc123",
      }),
    }),
  );

  assert.equal(res.status, 503);
  const body = await res.json();
  assert.equal(body.unknown, true);
  assert.equal(body.error, "unknown_outcome");
});
