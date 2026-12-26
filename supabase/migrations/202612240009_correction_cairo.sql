-- Bind manager corrections to the selected shift and Africa/Cairo calendar dates.
-- Do not rewrite historical punch rows in this migration.

CREATE OR REPLACE FUNCTION private.cairo_wall(p_at timestamptz)
RETURNS timestamp
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT p_at AT TIME ZONE 'Africa/Cairo';
$$;

CREATE OR REPLACE FUNCTION private.shift_candidate_dates(p_shift public.shift_instances)
RETURNS date[]
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT ARRAY(
    SELECT DISTINCT d
    FROM unnest(ARRAY[
      p_shift.workday,
      CASE WHEN p_shift.starts_at IS NULL THEN NULL ELSE private.cairo_date(p_shift.starts_at) END,
      CASE WHEN p_shift.ends_at IS NULL THEN NULL ELSE private.cairo_date(p_shift.ends_at) END
    ]) AS d
    WHERE d IS NOT NULL
    ORDER BY d
  );
$$;

CREATE OR REPLACE FUNCTION private.assert_shift_correction(
  p_shift public.shift_instances,
  p_occurred_at timestamptz
)
RETURNS void
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  cairo_day date := private.cairo_date(p_occurred_at);
BEGIN
  IF p_occurred_at IS NULL THEN
    RAISE EXCEPTION 'invalid_occurred_at' USING ERRCODE = 'P0001';
  END IF;
  IF NOT cairo_day = ANY (private.shift_candidate_dates(p_shift)) THEN
    RAISE EXCEPTION 'correction_date_mismatch' USING ERRCODE = 'P0001';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.amend_punch(
  p_company_id uuid,
  p_punch_id uuid,
  p_expected_version integer,
  p_action text,
  p_occurred_at timestamptz,
  p_voided boolean,
  p_reason text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  p public.punches%ROWTYPE;
  sh public.shift_instances%ROWTYPE;
  rev integer;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO p FROM public.punches WHERE company_id = p_company_id AND id = p_punch_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'punch_not_found' USING ERRCODE = 'P0001';
  END IF;
  IF p.version IS DISTINCT FROM p_expected_version THEN
    RAISE EXCEPTION 'version_conflict' USING ERRCODE = 'P0001';
  END IF;
  SELECT * INTO sh FROM public.shift_instances WHERE company_id = p_company_id AND id = p.shift_id;
  PERFORM private.assert_shift_correction(sh, coalesce(p_occurred_at, p.occurred_at));
  PERFORM private.bump_period(p_company_id, sh.branch_id, sh.workday);
  SELECT coalesce(max(revision), 0) + 1 INTO rev
  FROM public.punch_revisions WHERE company_id = p_company_id AND punch_id = p_punch_id;
  INSERT INTO public.punch_revisions (
    company_id, punch_id, revision, effective_action, occurred_at, shift_id, voided, reason, actor_id
  ) VALUES (
    p_company_id, p_punch_id, rev, coalesce(p_action, p.action), coalesce(p_occurred_at, p.occurred_at),
    p.shift_id, coalesce(p_voided, false), p_reason, uid
  );
  UPDATE public.punches SET version = version + 1 WHERE company_id = p_company_id AND id = p_punch_id;
  PERFORM private.rebuild_shift(p_company_id, p.shift_id);
  PERFORM private.append_audit(p_company_id, uid, 'punch', p_punch_id::text, 'amend', p_reason,
    jsonb_build_object('action', p.action, 'occurred_at', p.occurred_at),
    jsonb_build_object('action', p_action, 'occurred_at', p_occurred_at, 'voided', p_voided));
  RETURN jsonb_build_object(
    'punch_id', p_punch_id,
    'revision', rev,
    'version', p.version + 1,
    'occurred_at', coalesce(p_occurred_at, p.occurred_at),
    'workday', sh.workday
  );
END;
$$;

DROP FUNCTION IF EXISTS public.manual_punch(uuid, uuid, text, timestamptz, text);

CREATE OR REPLACE FUNCTION public.manual_punch(
  p_company_id uuid,
  p_employee_id uuid,
  p_action text,
  p_occurred_at timestamptz,
  p_reason text,
  p_shift_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  sh public.shift_instances%ROWTYPE;
  pid uuid;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  IF p_shift_id IS NOT NULL THEN
    SELECT * INTO sh
    FROM public.shift_instances
    WHERE company_id = p_company_id AND id = p_shift_id AND employee_id = p_employee_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'shift_not_found' USING ERRCODE = 'P0001';
    END IF;
  ELSE
    sh := private.ensure_shift(p_company_id, p_employee_id, p_occurred_at);
  END IF;
  PERFORM private.assert_shift_correction(sh, p_occurred_at);
  PERFORM private.bump_period(p_company_id, sh.branch_id, sh.workday);
  INSERT INTO public.punches (
    company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
  ) VALUES (
    p_company_id, p_employee_id, sh.branch_id, sh.assignment_id, sh.id, p_action, p_occurred_at, 'manual', uid, p_reason
  ) RETURNING id INTO pid;
  PERFORM private.rebuild_shift(p_company_id, sh.id);
  PERFORM private.append_audit(p_company_id, uid, 'punch', pid::text, 'manual', p_reason, NULL,
    jsonb_build_object('action', p_action, 'occurred_at', p_occurred_at, 'shift_id', sh.id));
  RETURN jsonb_build_object('punch_id', pid, 'shift_id', sh.id, 'workday', sh.workday);
END;
$$;

REVOKE ALL ON FUNCTION public.manual_punch(uuid, uuid, text, timestamptz, text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.manual_punch(uuid, uuid, text, timestamptz, text, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.amend_punch(uuid, uuid, integer, text, timestamptz, boolean, text) TO authenticated;
GRANT EXECUTE ON FUNCTION private.cairo_wall(timestamptz) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.shift_candidate_dates(public.shift_instances) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.assert_shift_correction(public.shift_instances, timestamptz) TO postgres, service_role;
