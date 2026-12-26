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
  fallbackEmployeeCode?: string,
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
      existingReceipt.employee_code ??
      result.employee_code ??
      fallbackEmployeeCode ??
      null,
    branch_name:
      existingReceipt.branch_name ?? result.branch_name ?? null,
  };
  return {
    ...result,
    ...receipt,
    receipt,
  };
}

export function createPreparePunchHandler(deps: HandlerDeps) {
  return async (req: Request): Promise<Response> => {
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

      const url = deps.getEnv("SUPABASE_URL");
      const serviceKey = deps.getEnv("SUPABASE_SERVICE_ROLE_KEY");
      if (!url || !serviceKey) {
        console.error("prepare-punch missing server configuration");
        return json(500, { ok: false, error: "unavailable" });
      }

      const rpcName = recover ? "employee_recover_punch" : "employee_prepare_punch";
      let rpc: Response;
      try {
        rpc = await deps.fetchImpl(`${url}/rest/v1/rpc/${rpcName}`, {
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

      const rawResult = (await rpc.json()) as Record<string, unknown>;
      const result = sanitizePunchResponse(
        normalizeReceiptResult(rawResult, employeeCode),
      );
      const status = result?.ok ? 200 : 400;
      return json(status, result);
    } catch (_err) {
      console.error("prepare-punch failed");
      return json(503, { ok: false, unknown: true, error: "unknown_outcome" });
    }
  };
}
