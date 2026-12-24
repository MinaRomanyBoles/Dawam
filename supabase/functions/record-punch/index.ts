const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function unknown(requestId: string) {
  return json(503, {
    ok: false,
    unknown: true,
    error: "unknown_outcome",
    request_id: requestId,
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json(405, { ok: false, error: "verification_failed" });
  }

  let requestId = "";
  try {
    const payload = await req.json();
    requestId = typeof payload?.request_id === "string" ? payload.request_id : "";
    const challenge = payload?.challenge;
    const branchToken = payload?.branch_token ?? null;
    const location = payload?.location ?? null;

    if (typeof requestId !== "string" || requestId.length === 0 || typeof challenge !== "string") {
      return json(400, { ok: false, error: "verification_failed" });
    }

    const url = Deno.env.get("SUPABASE_URL");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !serviceKey) {
      console.error("record-punch missing server configuration");
      return json(500, { ok: false, error: "unavailable" });
    }

    let rpc: Response;
    try {
      rpc = await fetch(`${url}/rest/v1/rpc/employee_record_punch`, {
        method: "POST",
        headers: {
          apikey: serviceKey,
          Authorization: `Bearer ${serviceKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          p_request_id: requestId,
          p_challenge: challenge,
          p_branch_token: branchToken,
          p_lat: location?.lat ?? null,
          p_lng: location?.lng ?? null,
          p_accuracy_m: location?.accuracy_m ?? null,
          p_measured_at: location?.measured_at ?? null,
        }),
      });
    } catch (_transport) {
      console.error("record-punch rpc transport failed");
      return unknown(requestId);
    }

    if (!rpc.ok) {
      console.error("record-punch rpc http failed", rpc.status);
      return unknown(requestId);
    }

    let result: Record<string, unknown>;
    try {
      result = await rpc.json();
    } catch (_read) {
      console.error("record-punch rpc body unreadable");
      return unknown(requestId);
    }

    if (result?.ok === true) {
      return json(200, result);
    }
    if (typeof result?.error === "string" && result.error !== "unknown_outcome") {
      return json(400, result);
    }
    return unknown(requestId);
  } catch (_err) {
    console.error("record-punch failed");
    if (requestId) {
      return unknown(requestId);
    }
    return json(400, { ok: false, error: "verification_failed" });
  }
});
