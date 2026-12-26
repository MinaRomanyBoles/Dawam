-- Company-wide schedule/exception bumps, month summary without max_rows,
-- and a stable CSV export of the stored run.

CREATE OR REPLACE FUNCTION public.save_schedule(
  p_company_id uuid,
  p_payload jsonb,
  p_expected_version integer DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  new_id uuid;
  start_on date := (p_payload->>'start_on')::date;
  end_on date := (p_payload->>'end_on')::date;
  branch uuid := (p_payload->>'branch_id')::uuid;
  emp uuid := (p_payload->>'employee_id')::uuid;
  rec record;
  d date;
BEGIN
  IF branch IS NULL AND emp IS NOT NULL THEN
    SELECT a.branch_id INTO branch FROM public.assignments a
    WHERE a.company_id = p_company_id AND a.employee_id = emp AND a.active_dates @> start_on
    LIMIT 1;
  END IF;
  IF branch IS NULL THEN
    FOR rec IN SELECT b.id FROM public.branches b WHERE b.company_id = p_company_id AND b.archived_at IS NULL LOOP
      d := start_on;
      WHILE d < coalesce(end_on, start_on + 1) LOOP
        PERFORM private.lock_branch_month(p_company_id, rec.id, d, NULL);
        d := (date_trunc('month', d) + interval '1 month')::date;
      END LOOP;
    END LOOP;
  ELSE
    d := start_on;
    WHILE d < coalesce(end_on, start_on + 1) LOOP
      PERFORM private.lock_branch_month(p_company_id, branch, d, p_expected_version);
      d := (date_trunc('month', d) + interval '1 month')::date;
    END LOOP;
  END IF;

  INSERT INTO public.schedule_versions (
    company_id, branch_id, employee_id, active_dates, week_pattern, timezone
  ) VALUES (
    p_company_id, (p_payload->>'branch_id')::uuid, emp,
    daterange(start_on, end_on, '[)'), p_payload->'week_pattern', 'Africa/Cairo'
  ) RETURNING id INTO new_id;

  IF branch IS NULL THEN
    FOR rec IN SELECT b.id FROM public.branches b WHERE b.company_id = p_company_id AND b.archived_at IS NULL LOOP
      d := start_on;
      WHILE d < coalesce(end_on, start_on + 1) LOOP
        PERFORM private.bump_period(p_company_id, rec.id, d);
        d := (date_trunc('month', d) + interval '1 month')::date;
      END LOOP;
    END LOOP;
  ELSE
    d := start_on;
    WHILE d < coalesce(end_on, start_on + 1) LOOP
      PERFORM private.bump_period(p_company_id, branch, d);
      d := (date_trunc('month', d) + interval '1 month')::date;
    END LOOP;
  END IF;
  PERFORM private.append_audit(p_company_id, uid, 'schedule', new_id::text, 'save', NULL, NULL, p_payload);
  RETURN jsonb_build_object('id', new_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.save_exception(
  p_company_id uuid,
  p_payload jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  new_id uuid;
  conflict boolean;
  v_workday date := (p_payload->>'workday')::date;
  v_branch uuid := (p_payload->>'branch_id')::uuid;
  v_employee uuid := (p_payload->>'employee_id')::uuid;
  rec record;
BEGIN
  IF p_payload->>'kind' = 'mission' THEN
    SELECT EXISTS (
      SELECT 1 FROM public.exceptions e
      WHERE e.company_id = p_company_id
        AND e.workday = v_workday
        AND e.kind IN ('holiday', 'rest')
        AND e.employee_id IS NOT DISTINCT FROM v_employee
        AND e.branch_id IS NOT DISTINCT FROM v_branch
    ) INTO conflict;
    IF conflict AND coalesce((p_payload->>'resolve_conflict')::boolean, false) IS NOT TRUE THEN
      RAISE EXCEPTION 'mission_conflict' USING ERRCODE = 'P0001';
    END IF;
  END IF;
  IF v_branch IS NULL AND v_employee IS NOT NULL THEN
    SELECT a.branch_id INTO v_branch FROM public.assignments a
    WHERE a.company_id = p_company_id AND a.employee_id = v_employee AND a.active_dates @> v_workday
    LIMIT 1;
  END IF;
  IF v_branch IS NULL THEN
    FOR rec IN SELECT b.id FROM public.branches b WHERE b.company_id = p_company_id AND b.archived_at IS NULL LOOP
      PERFORM private.lock_branch_month(p_company_id, rec.id, v_workday, NULL);
    END LOOP;
  ELSE
    PERFORM private.lock_branch_month(p_company_id, v_branch, v_workday, NULL);
  END IF;
  INSERT INTO public.exceptions (
    company_id, branch_id, employee_id, workday, kind, shift_override, reason
  ) VALUES (
    p_company_id, (p_payload->>'branch_id')::uuid, v_employee, v_workday,
    p_payload->>'kind', p_payload->'shift_override', p_payload->>'reason'
  ) RETURNING id INTO new_id;
  IF v_branch IS NULL THEN
    FOR rec IN SELECT b.id FROM public.branches b WHERE b.company_id = p_company_id AND b.archived_at IS NULL LOOP
      PERFORM private.bump_period(p_company_id, rec.id, v_workday);
    END LOOP;
  ELSE
    PERFORM private.bump_period(p_company_id, v_branch, v_workday);
  END IF;
  PERFORM private.append_audit(p_company_id, uid, 'exception', new_id::text, 'save', p_payload->>'reason', NULL, p_payload);
  RETURN jsonb_build_object('id', new_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.read_month_summary(
  p_company_id uuid,
  p_employee_id uuid,
  p_month text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  recorded bigint;
  late bigint;
  present integer;
  month_start date;
  month_end date;
BEGIN
  IF p_month IS NULL OR p_month !~ '^\d{4}-\d{2}$' THEN
    RAISE EXCEPTION 'invalid_month' USING ERRCODE = 'P0001';
  END IF;
  month_start := (p_month || '-01')::date;
  month_end := (month_start + interval '1 month')::date;
  SELECT
    coalesce(sum(od.recorded), 0),
    coalesce(sum(od.late), 0),
    count(*) FILTER (WHERE od.recorded > 0)
  INTO recorded, late, present
  FROM public.operational_days od
  WHERE od.company_id = p_company_id
    AND od.employee_id = p_employee_id
    AND od.workday >= month_start
    AND od.workday < month_end;
  RETURN jsonb_build_object(
    'recorded_minutes', recorded / 60000000,
    'late_minutes', late / 60000000,
    'present_days', present,
    'month', p_month
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.export_csv(p_company_id uuid, p_run_id uuid, p_filters jsonb)
RETURNS text
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  run public.report_runs%ROWTYPE;
  rec record;
  csv text := E'\uFEFF';
  cols text[];
  k text;
  line text;
BEGIN
  SELECT * INTO run FROM public.report_runs
  WHERE company_id = p_company_id AND id = p_run_id AND status = 'success';
  IF NOT FOUND OR run.filters IS DISTINCT FROM p_filters THEN
    RAISE EXCEPTION 'report_mismatch';
  END IF;
  IF run.report_type = 'punches' THEN
    cols := ARRAY['punch_id', 'employee_code', 'name', 'action', 'occurred_at', 'source'];
  ELSIF run.report_type = 'summary' THEN
    cols := ARRAY['employee_code', 'name', 'recorded', 'late', 'gap', 'shortfall', 'after_shift'];
  ELSE
    cols := ARRAY['employee_code', 'name', 'workday', 'status', 'partial', 'recorded', 'inside', 'shortfall', 'late', 'early', 'gap', 'after_shift'];
  END IF;
  SELECT string_agg(private.csv_cell(c), ',' ORDER BY ord) INTO line
  FROM unnest(cols) WITH ORDINALITY AS t(c, ord);
  csv := csv || line || E'\n';
  FOR rec IN
    SELECT payload FROM public.report_rows
    WHERE company_id = p_company_id AND run_id = p_run_id
    ORDER BY row_no
  LOOP
    line := '';
    FOREACH k IN ARRAY cols LOOP
      IF line <> '' THEN line := line || ','; END IF;
      line := line || private.csv_cell(rec.payload->>k);
    END LOOP;
    csv := csv || line || E'\n';
  END LOOP;
  RETURN csv;
END;
$$;

GRANT EXECUTE ON FUNCTION public.save_schedule(uuid, jsonb, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_exception(uuid, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.read_month_summary(uuid, uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.export_csv(uuid, uuid, jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.read_month_summary(uuid, uuid, text) FROM PUBLIC, anon;
