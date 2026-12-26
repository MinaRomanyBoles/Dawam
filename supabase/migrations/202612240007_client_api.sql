-- Read helpers and assignment termination for the Flutter manager client.
-- Existing write RPCs keep their p_* signatures.

CREATE OR REPLACE FUNCTION public.change_assignment(
  p_company_id uuid,
  p_employee_id uuid,
  p_to_branch_id uuid,
  p_effective_on date,
  p_to_department_id uuid DEFAULT NULL,
  p_kind text DEFAULT 'transfer'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  cur public.assignments%ROWTYPE;
  tid uuid;
  today date := private.cairo_date(now());
BEGIN
  IF p_kind = 'terminate' THEN
    UPDATE public.assignments
    SET active_dates = daterange(lower(active_dates), today, '[)'),
        version = version + 1,
        updated_at = now()
    WHERE company_id = p_company_id
      AND employee_id = p_employee_id
      AND active_dates @> today;
    UPDATE public.employees
    SET archived_at = now(), version = version + 1, updated_at = now()
    WHERE company_id = p_company_id AND id = p_employee_id;
    PERFORM private.append_audit(p_company_id, uid, 'employee', p_employee_id::text, 'terminate', NULL, NULL, '{}'::jsonb);
    RETURN jsonb_build_object('ok', true, 'kind', 'terminate');
  END IF;

  SELECT * INTO cur FROM public.assignments
  WHERE company_id = p_company_id AND employee_id = p_employee_id AND active_dates @> (p_effective_on - 1)
  ORDER BY lower(active_dates) DESC LIMIT 1;
  IF p_kind = 'rehire' THEN
    INSERT INTO public.assignments (company_id, employee_id, branch_id, department_id, active_dates, entry_reason)
    VALUES (p_company_id, p_employee_id, p_to_branch_id, p_to_department_id, daterange(p_effective_on, NULL, '[)'), 'rehire');
    UPDATE public.employees SET archived_at = NULL, version = version + 1, updated_at = now()
    WHERE company_id = p_company_id AND id = p_employee_id;
    RETURN jsonb_build_object('ok', true, 'kind', 'rehire');
  END IF;
  INSERT INTO public.transfers (
    company_id, employee_id, from_assignment_id, to_branch_id, to_department_id, effective_on, state
  ) VALUES (
    p_company_id, p_employee_id, cur.id, p_to_branch_id, p_to_department_id, p_effective_on, 'pending'
  ) RETURNING id INTO tid;
  PERFORM private.append_audit(p_company_id, uid, 'transfer', tid::text, 'schedule', NULL, NULL,
    jsonb_build_object('effective_on', p_effective_on, 'to_branch_id', p_to_branch_id));
  RETURN jsonb_build_object('ok', true, 'transfer_id', tid);
END;
$$;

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
  emp public.employees%ROWTYPE;
  secret public.employee_secrets%ROWTYPE;
  existing public.punch_attempts%ROWTYPE;
  punch public.punches%ROWTYPE;
BEGIN
  IF p_request_id IS NULL OR p_action NOT IN ('IN', 'OUT') OR p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN
    RETURN private.generic_fail(0);
  END IF;
  SELECT * INTO emp FROM public.employees WHERE employee_code = btrim(coalesce(p_employee_code, ''));
  IF NOT FOUND THEN
    RETURN private.generic_fail(0);
  END IF;
  SELECT * INTO secret FROM public.employee_secrets
  WHERE company_id = emp.company_id AND employee_id = emp.id;
  IF NOT FOUND OR secret.pin_hash IS DISTINCT FROM extensions.crypt(p_pin, secret.pin_hash) THEN
    RETURN private.generic_fail(0);
  END IF;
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
      'employee_code', emp.employee_code
    );
  END IF;
  RETURN jsonb_build_object('ok', false, 'error', 'request_final', 'reason', existing.reason_code);
END;
$$;

REVOKE ALL ON FUNCTION public.employee_recover_punch(uuid,text,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_recover_punch(uuid,text,text,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.change_assignment(uuid,uuid,uuid,date,uuid,text) TO authenticated;
