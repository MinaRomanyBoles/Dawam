-- Pair equal server timestamps as IN before OUT so a completed day stays complete.

CREATE OR REPLACE FUNCTION private.effective_punches(p_company_id uuid, p_shift_id uuid)
RETURNS TABLE (punch_id uuid, action text, occurred_at timestamptz, voided boolean)
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT p.id,
         coalesce(r.effective_action, p.action),
         coalesce(r.occurred_at, p.occurred_at),
         coalesce(r.voided, false)
  FROM public.punches p
  LEFT JOIN LATERAL (
    SELECT pr.effective_action, pr.occurred_at, pr.voided, pr.shift_id
    FROM public.punch_revisions pr
    WHERE pr.company_id = p.company_id AND pr.punch_id = p.id
    ORDER BY pr.revision DESC
    LIMIT 1
  ) r ON true
  WHERE p.company_id = p_company_id
    AND coalesce(r.shift_id, p.shift_id) = p_shift_id
    AND coalesce(r.voided, false) = false
  ORDER BY coalesce(r.occurred_at, p.occurred_at),
           CASE coalesce(r.effective_action, p.action) WHEN 'IN' THEN 0 ELSE 1 END,
           p.id;
$$;

GRANT EXECUTE ON FUNCTION private.effective_punches(uuid, uuid) TO postgres, service_role;
