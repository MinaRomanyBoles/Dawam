-- Recovered receipts must include the saved branch name.
-- Do not rewrite earlier applied migrations.
CREATE OR REPLACE FUNCTION public.employee_recover_punch(
  p_request_id uuid,
  p_employee_code text,
  p_pin text,
  p_action text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  code text := btrim(coalesce(p_employee_code, ''));
  retry integer;
  emp public.employees%ROWTYPE;
  secret public.employee_secrets%ROWTYPE;
  existing public.punch_attempts%ROWTYPE;
  punch public.punches%ROWTYPE;
BEGIN
  IF p_request_id IS NULL OR p_action NOT IN ('IN', 'OUT') OR p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN
    RETURN private.generic_fail(0);
  END IF;
  retry := private.rate_locked(code);
  IF retry > 0 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'rate_limited', 'retry_after_s', retry);
  END IF;
  SELECT * INTO emp FROM public.employees WHERE employee_code = code;
  IF NOT FOUND THEN
    retry := private.rate_fail(code);
    RETURN private.generic_fail(retry);
  END IF;
  SELECT * INTO secret FROM public.employee_secrets
  WHERE company_id = emp.company_id AND employee_id = emp.id;
  IF NOT FOUND OR secret.pin_hash IS DISTINCT FROM extensions.crypt(p_pin, secret.pin_hash) THEN
    retry := private.rate_fail(code);
    RETURN private.generic_fail(retry);
  END IF;
  PERFORM private.rate_clear(code);
  SELECT * INTO existing FROM public.punch_attempts WHERE request_id = p_request_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'not_found');
  END IF;
  IF existing.employee_id IS DISTINCT FROM emp.id OR existing.action IS DISTINCT FROM p_action THEN
    RETURN jsonb_build_object('ok', false, 'error', 'request_conflict');
  END IF;
  IF existing.result = 'accepted' THEN
    SELECT * INTO punch FROM public.punches WHERE company_id = emp.company_id AND attempt_id = existing.id;
    RETURN jsonb_build_object(
      'ok', true, 'replay', true, 'accepted', true,
      'request_id', p_request_id, 'punch_id', punch.id,
      'action', punch.action, 'occurred_at', punch.occurred_at,
      'employee_code', emp.employee_code,
      'branch_name', (SELECT b.name FROM public.branches b WHERE b.company_id = emp.company_id AND b.id = punch.branch_id)
    );
  END IF;
  RETURN jsonb_build_object('ok', false, 'error', 'request_final', 'reason', existing.reason_code);
END;
$$;

REVOKE ALL ON FUNCTION public.employee_recover_punch(uuid, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_recover_punch(uuid, text, text, text) TO service_role;
