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
    const employeeCode = payload?.employee_code;
    const pin = payload?.pin;
    const action = payload?.action;
    const branchToken = payload?.branch_token ?? null;
    const recover = payload?.recover === true;

    if (
      typeof requestId !== "string" ||
      typeof employeeCode !== "string" ||
      typeof pin !== "string" ||
      (action !== "IN" && action !== "OUT")
    ) {
      return json(400, { ok: false, error: "verification_failed" });
    }

    const url = Deno.env.get("SUPABASE_URL");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !serviceKey) {
      console.error("prepare-punch missing server configuration");
      return json(500, { ok: false, error: "unavailable" });
    }

    const rpcName = recover ? "employee_recover_punch" : "employee_prepare_punch";
    let rpc: Response;
    try {
      rpc = await fetch(`${url}/rest/v1/rpc/${rpcName}`, {
        method: "POST",
        headers: {
          apikey: serviceKey,
          Authorization: `Bearer ${serviceKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          p_request_id: requestId,
          p_employee_code: employeeCode,
          p_pin: pin,
          p_action: action,
          ...(recover ? {} : { p_branch_token: branchToken }),
        }),
      });
    } catch (_transport) {
      console.error("prepare-punch rpc transport failed");
      return json(503, {
        ok: false,
        unknown: true,
        error: "unknown_outcome",
        request_id: requestId,
      });
    }

    if (!rpc.ok) {
      console.error("prepare-punch rpc failed", rpc.status);
      return json(503, {
        ok: false,
        unknown: true,
        error: "unknown_outcome",
        request_id: requestId,
      });
    }

    const result = await rpc.json();
    if (result?.accepted === true && result?.punch_id) {
      result.receipt = {
        request_id: result.request_id,
        punch_id: result.punch_id,
        action: result.action,
        occurred_at: result.occurred_at,
        employee_code: employeeCode,
      };
    }
    const status = result?.ok ? 200 : 400;
    return json(status, result);
  } catch (_err) {
    console.error("prepare-punch failed");
    return json(503, { ok: false, unknown: true, error: "unknown_outcome" });
  }
});
