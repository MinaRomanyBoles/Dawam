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

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json(405, { ok: false, error: "verification_failed" });
  }

  try {
    const payload = await req.json();
    const requestId = payload?.request_id;
    const challenge = payload?.challenge;
    const branchToken = payload?.branch_token ?? null;
    const location = payload?.location ?? null;

    if (typeof requestId !== "string" || typeof challenge !== "string") {
      return json(400, { ok: false, error: "verification_failed" });
    }

    const url = Deno.env.get("SUPABASE_URL");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !serviceKey) {
      console.error("record-punch missing server configuration");
      return json(500, { ok: false, error: "unavailable" });
    }

    const rpc = await fetch(`${url}/rest/v1/rpc/employee_record_punch`, {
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

    if (!rpc.ok) {
      console.error("record-punch rpc failed", rpc.status);
      return json(400, { ok: false, error: "verification_failed" });
    }

    const result = await rpc.json();
    const status = result?.ok ? 200 : 400;
    return json(status, result);
  } catch (_err) {
    console.error("record-punch failed");
    return json(400, { ok: false, error: "verification_failed" });
  }
});
