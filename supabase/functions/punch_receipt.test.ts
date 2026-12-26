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

test("prepare-punch forwards effective allowed_radius_m and strips branch coordinates", async () => {
  const rpcBody = {
    ok: true,
    challenge: "chal-25",
    requires_qr: true,
    requires_location: true,
    allowed_radius_m: 25,
    verification_radius_m: 25,
    lat: 30.0444,
    lng: 31.2357,
    action: "IN",
    request_id: "88888888-8888-8888-8888-888888888888",
  };

  const handler = createPreparePunchHandler({
    getEnv: env,
    fetchImpl: async () => new Response(JSON.stringify(rpcBody), { status: 200 }),
  });

  const res = await handler(
    new Request("http://local/prepare-punch", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        request_id: rpcBody.request_id,
        employee_code: "000010",
        pin: "123456",
        action: "IN",
      }),
    }),
  );

  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.allowed_radius_m, 25);
  assert.equal(body.verification_radius_m, 25);
  assert.equal("lat" in body, false);
  assert.equal("lng" in body, false);
});

test("record-punch ignores client-supplied radius and forwards server allowed_radius_m on rejection", async () => {
  let forwardedBody: Record<string, unknown> = {};
  const handler = createRecordPunchHandler({
    getEnv: env,
    fetchImpl: async (_url, init) => {
      forwardedBody = JSON.parse(String(init?.body ?? "{}"));
      return new Response(
        JSON.stringify({
          ok: false,
          error: "location_outside",
          distance_m: 40.0,
          allowed_radius_m: 25,
          verification_radius_m: 25,
          lat: 30.0444,
          lng: 31.2357,
        }),
        { status: 200 },
      );
    },
  });

  const res = await handler(
    new Request("http://local/record-punch", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        request_id: "99999999-9999-9999-9999-999999999999",
        challenge: "chal-25",
        allowed_radius_m: 9999,
        verification_radius_m: 9999,
        location: {
          lat: 30.0448,
          lng: 31.2357,
          accuracy_m: 5,
          measured_at: "2026-12-26T09:00:00Z",
          radius: 9999,
        },
      }),
    }),
  );

  assert.equal(res.status, 400);
  assert.equal("p_verification_radius_m" in forwardedBody, false);
  assert.equal("p_allowed_radius_m" in forwardedBody, false);
  assert.equal("allowed_radius_m" in forwardedBody, false);
  const body = await res.json();
  assert.equal(body.error, "location_outside");
  assert.equal(body.distance_m, 40.0);
  assert.equal(body.allowed_radius_m, 25);
  assert.equal(body.verification_radius_m, 25);
  assert.equal("lat" in body, false);
  assert.equal("lng" in body, false);
});

test("record-punch forwards refreshed allowed_radius_m on policy_changed without leaking coordinates", async () => {
  const handler = createRecordPunchHandler({
    getEnv: env,
    fetchImpl: async () =>
      new Response(
        JSON.stringify({
          ok: false,
          error: "policy_changed",
          requires_qr: false,
          requires_location: true,
          allowed_radius_m: 100,
          verification_radius_m: 100,
          latitude: 30.0444,
          longitude: 31.2357,
        }),
        { status: 200 },
      ),
  });

  const res = await handler(
    new Request("http://local/record-punch", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        request_id: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
        challenge: "stale-chal",
      }),
    }),
  );

  assert.equal(res.status, 400);
  const body = await res.json();
  assert.equal(body.error, "policy_changed");
  assert.equal(body.allowed_radius_m, 100);
  assert.equal(body.verification_radius_m, 100);
  assert.equal("latitude" in body, false);
  assert.equal("longitude" in body, false);
});

test("T35/Q47 monitoring privacy: Edge logs emit only error codes without PII, PINs, tokens, or coordinates", async () => {
  const captured: string[] = [];
  const origError = console.error;
  const origWarn = console.warn;
  const origLog = console.log;
  console.error = (...args: unknown[]) => captured.push(args.map(String).join(" "));
  console.warn = (...args: unknown[]) => captured.push(args.map(String).join(" "));
  console.log = (...args: unknown[]) => captured.push(args.map(String).join(" "));

  const secretPin = "918273";
  const secretEmpCode = "EMP-778899";
  const secretToken = "qr-secret-token-xyz";
  const secretLat = "30.0448498";
  const secretLng = "31.2357123";

  try {
    // 1. Failed credentials (prepare-punch 401/400)
    const prepFail = createPreparePunchHandler({
      getEnv: env,
      fetchImpl: async () =>
        new Response(JSON.stringify({ ok: false, error: "invalid_credentials" }), {
          status: 400,
        }),
    });
    await prepFail(
      new Request("http://local/prepare-punch", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          request_id: "11111111-1111-1111-1111-111111111111",
          employee_code: secretEmpCode,
          pin: secretPin,
          action: "IN",
          branch_token: secretToken,
        }),
      }),
    );

    // 2. Outside-range rejection (record-punch with GPS coordinates)
    const recOutside = createRecordPunchHandler({
      getEnv: env,
      fetchImpl: async () =>
        new Response(
          JSON.stringify({
            ok: false,
            error: "location_outside",
            distance_m: 62.5,
            allowed_radius_m: 25,
            lat: Number(secretLat),
            lng: Number(secretLng),
          }),
          { status: 200 },
        ),
    });
    const outRes = await recOutside(
      new Request("http://local/record-punch", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          request_id: "22222222-2222-2222-2222-222222222222",
          challenge: secretToken,
          lat: Number(secretLat),
          lng: Number(secretLng),
          accuracy_m: 5,
        }),
      }),
    );
    const outBody = JSON.stringify(await outRes.json());
    assert.equal(outBody.includes(secretLat), false);
    assert.equal(outBody.includes(secretLng), false);

    // 3. Network/transport failure (record-punch 503 unknown_outcome)
    const recDrop = createRecordPunchHandler({
      getEnv: env,
      fetchImpl: async () => {
        throw new Error(`socket drop near ${secretLat},${secretLng} for ${secretEmpCode}`);
      },
    });
    await recDrop(
      new Request("http://local/record-punch", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          request_id: "33333333-3333-3333-3333-333333333333",
          challenge: secretToken,
          lat: Number(secretLat),
          lng: Number(secretLng),
        }),
      }),
    );
  } finally {
    console.error = origError;
    console.warn = origWarn;
    console.log = origLog;
  }

  const combined = captured.join("\n");
  assert.equal(combined.includes(secretPin), false, "PIN must never appear in logs");
  assert.equal(combined.includes(secretEmpCode), false, "employee code must never appear in logs");
  assert.equal(combined.includes(secretToken), false, "token/challenge must never appear in logs");
  assert.equal(combined.includes(secretLat), false, "latitude must never appear in logs");
  assert.equal(combined.includes(secretLng), false, "longitude must never appear in logs");
});
