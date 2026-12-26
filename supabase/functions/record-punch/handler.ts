export const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export interface HandlerDeps {
  getEnv: (key: string) => string | undefined;
  fetchImpl: typeof fetch;
}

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

export function sanitizePunchResponse(
  result: Record<string, unknown>,
): Record<string, unknown> {
  const sanitized: Record<string, unknown> = { ...result };
  // Never expose trusted branch coordinates in any employee-facing response.
  delete sanitized.lat;
  delete sanitized.lng;
  delete sanitized.latitude;
  delete sanitized.longitude;
  delete sanitized.branch_lat;
  delete sanitized.branch_lng;
  const radius =
    typeof sanitized.allowed_radius_m === "number"
      ? sanitized.allowed_radius_m
      : typeof sanitized.verification_radius_m === "number"
      ? sanitized.verification_radius_m
      : undefined;
  if (radius !== undefined && Number.isInteger(radius) && radius > 0) {
    sanitized.allowed_radius_m = radius;
    sanitized.verification_radius_m = radius;
  }
  return sanitized;
}

export function normalizeReceiptResult(
  result: Record<string, unknown>,
): Record<string, unknown> {
  if (result?.accepted !== true || !result?.punch_id) {
    return result;
  }
  const existingReceipt =
    result.receipt && typeof result.receipt === "object"
      ? (result.receipt as Record<string, unknown>)
      : {};
  const receipt = {
    request_id: existingReceipt.request_id ?? result.request_id,
    punch_id: existingReceipt.punch_id ?? result.punch_id,
    action: existingReceipt.action ?? result.action,
    occurred_at: existingReceipt.occurred_at ?? result.occurred_at,
    employee_code:
      existingReceipt.employee_code ?? result.employee_code ?? null,
    branch_name:
      existingReceipt.branch_name ?? result.branch_name ?? null,
  };
  return {
    ...result,
    ...receipt,
    receipt,
  };
}

export function createRecordPunchHandler(deps: HandlerDeps) {
  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") {
      return new Response("ok", { headers: corsHeaders });
    }
    if (req.method !== "POST") {
      return json(405, { ok: false, error: "verification_failed" });
    }

    let requestId = "";
    try {
      const payload = await req.json();
      requestId =
        typeof payload?.request_id === "string" ? payload.request_id : "";
      const challenge = payload?.challenge;
      const branchToken = payload?.branch_token ?? null;
      const location = payload?.location ?? null;

      if (
        typeof requestId !== "string" ||
        requestId.length === 0 ||
        typeof challenge !== "string"
      ) {
        return json(400, { ok: false, error: "verification_failed" });
      }

      const url = deps.getEnv("SUPABASE_URL");
      const serviceKey = deps.getEnv("SUPABASE_SERVICE_ROLE_KEY");
      if (!url || !serviceKey) {
        console.error("record-punch missing server configuration");
        return json(500, { ok: false, error: "unavailable" });
      }

      let rpc: Response;
      try {
        rpc = await deps.fetchImpl(`${url}/rest/v1/rpc/employee_record_punch`, {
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

      let rawResult: Record<string, unknown>;
      try {
        rawResult = (await rpc.json()) as Record<string, unknown>;
      } catch (_read) {
        console.error("record-punch rpc body unreadable");
        return unknown(requestId);
      }

      if (rawResult?.ok === true) {
        return json(200, sanitizePunchResponse(normalizeReceiptResult(rawResult)));
      }
      if (
        typeof rawResult?.error === "string" &&
        rawResult.error !== "unknown_outcome"
      ) {
        return json(400, sanitizePunchResponse(rawResult));
      }
      return unknown(requestId);
    } catch (_err) {
      console.error("record-punch failed");
      if (requestId) {
        return unknown(requestId);
      }
      return json(400, { ok: false, error: "verification_failed" });
    }
  };
}
