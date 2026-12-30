-- Phase 1 correctness: mission coverage, atomic import, effective assignments.
-- Forward-only. Do not edit applied migrations 001-033.

CREATE OR REPLACE FUNCTION private.compute_metrics(
  p_shift_start timestamptz,
  p_shift_end timestamptz,
  p_spans tstzrange[],
  p_day_kind text,
  p_data_complete boolean,
  p_late_decision bigint DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  merged tstzrange[];
  span tstzrange;
  shift_range tstzrange;
  recorded bigint := 0;
  inside bigint := 0;
  before_shift bigint := 0;
  after_shift bigint := 0;
  off_day bigint := 0;
  gap bigint := 0;
  late bigint := 0;
  early bigint := 0;
  shortfall bigint := 0;
  shift_len bigint := 0;
  prev_end timestamptz;
  first_in timestamptz;
  last_inside_end timestamptz;
  left_before_start boolean := false;
  returned_late boolean := false;
  status text;
  partial boolean := NOT coalesce(p_data_complete, false);
  r tstzrange;
BEGIN
  merged := private.merge_ranges(private.sort_ranges(p_spans));
  IF p_shift_start IS NOT NULL AND p_shift_end IS NOT NULL THEN
    shift_range := tstzrange(p_shift_start, p_shift_end, '[)');
    shift_len := private.range_len_us(shift_range);
  END IF;

  FOREACH span IN ARRAY merged LOOP
    recorded := recorded + private.range_len_us(span);
    IF shift_range IS NOT NULL THEN
      inside := inside + private.intersect_len_us(span, shift_range);
      IF lower(span) < p_shift_start THEN
        before_shift := before_shift + private.us_between(lower(span), LEAST(upper(span), p_shift_start));
      END IF;
      IF upper(span) > p_shift_end THEN
        after_shift := after_shift + private.us_between(GREATEST(lower(span), p_shift_end), upper(span));
      END IF;
      IF prev_end IS NOT NULL AND lower(span) > prev_end THEN
        gap := gap + private.intersect_len_us(tstzrange(prev_end, lower(span), '[)'), shift_range);
      END IF;
      prev_end := upper(span);
      IF first_in IS NULL AND upper(span) > p_shift_start AND lower(span) < p_shift_end THEN
        first_in := GREATEST(lower(span), p_shift_start);
      END IF;
      IF upper(span) > p_shift_start AND lower(span) < p_shift_end THEN
        last_inside_end := LEAST(upper(span), p_shift_end);
      END IF;
      IF upper(span) <= p_shift_start THEN
        left_before_start := true;
      END IF;
      IF left_before_start AND lower(span) > p_shift_start THEN
        returned_late := true;
      END IF;
    END IF;
  END LOOP;

  IF p_day_kind IN ('holiday', 'rest', 'leave', 'off_service') THEN
    off_day := recorded;
    inside := 0;
    before_shift := 0;
    after_shift := 0;
    gap := 0;
    late := 0;
    early := 0;
    shortfall := 0;
    status := CASE WHEN recorded > 0 THEN 'off_day_work' ELSE p_day_kind END;
    RETURN jsonb_build_object(
      'status', status, 'partial', partial, 'recorded', recorded, 'inside', inside,
      'covered', 0, 'before_shift', 0, 'after_shift', 0, 'off_day', off_day,
      'late', NULL, 'early', NULL, 'gap', 0, 'shortfall', 0
    );
  END IF;

  IF p_day_kind = 'exempt' AND recorded = 0 AND coalesce(p_data_complete, false) THEN
    RETURN jsonb_build_object(
      'status', 'exempt', 'partial', false, 'recorded', 0, 'inside', 0,
      'covered', 0, 'before_shift', 0, 'after_shift', 0, 'off_day', 0,
      'late', NULL, 'early', NULL, 'gap', 0, 'shortfall', 0
    );
  END IF;

  -- Full mission coverage applies only when there are no effective punches
  -- and pairing is complete. A lone IN/OUT or other incomplete pair stays partial.
  IF p_day_kind = 'mission' AND recorded = 0 AND coalesce(p_data_complete, false) THEN
    RETURN jsonb_build_object(
      'status', 'mission', 'partial', false, 'recorded', 0, 'inside', 0,
      'covered', shift_len, 'before_shift', 0, 'after_shift', 0, 'off_day', 0,
      'late', NULL, 'early', NULL, 'gap', 0, 'shortfall', 0
    );
  END IF;

  IF p_day_kind = 'missing_schedule' THEN
    RETURN jsonb_build_object(
      'status', 'review', 'partial', true, 'recorded', recorded, 'inside', NULL,
      'covered', NULL, 'before_shift', NULL, 'after_shift', NULL, 'off_day', 0,
      'late', NULL, 'early', NULL, 'gap', NULL, 'shortfall', NULL
    );
  END IF;

  IF NOT p_data_complete THEN
    shortfall := NULL;
    late := NULL;
    early := NULL;
    status := 'partial';
  ELSE
    shortfall := GREATEST(shift_len - inside, 0);
    IF inside = 0 AND recorded >= 0 AND p_day_kind = 'work' THEN
      status := 'absent';
      late := NULL;
      early := NULL;
    ELSE
      status := CASE WHEN p_day_kind = 'mission' THEN 'mission' ELSE 'present' END;
      IF returned_late THEN
        late := p_late_decision;
      ELSIF first_in IS NOT NULL AND first_in > p_shift_start THEN
        late := private.us_between(p_shift_start, first_in);
      ELSE
        late := 0;
      END IF;
      IF last_inside_end IS NOT NULL AND last_inside_end < p_shift_end THEN
        early := private.us_between(last_inside_end, p_shift_end);
      ELSE
        early := 0;
      END IF;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'status', status,
    'partial', partial,
    'recorded', recorded,
    'inside', inside,
    'covered', inside,
    'before_shift', before_shift,
    'after_shift', after_shift,
    'off_day', CASE WHEN p_day_kind IN ('work', 'mission') THEN 0 ELSE recorded END,
    'late', late,
    'early', early,
    'gap', gap,
    'shortfall', shortfall
  );
END;
$$;

CREATE OR REPLACE FUNCTION private.resolve_import_branch(
  p_company_id uuid,
  p_row jsonb,
  p_default_branch_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  raw text;
  found uuid;
BEGIN
  raw := nullif(btrim(coalesce(p_row->>'branch_id', '')), '');
  IF raw IS NOT NULL THEN
    SELECT b.id INTO found
    FROM public.branches b
    WHERE b.company_id = p_company_id
      AND b.archived_at IS NULL
      AND b.id::text = raw;
    RETURN found;
  END IF;
  raw := nullif(btrim(coalesce(p_row->>'branch_name', p_row->>'branch', '')), '');
  IF raw IS NOT NULL THEN
    SELECT b.id INTO found
    FROM public.branches b
    WHERE b.company_id = p_company_id
      AND b.archived_at IS NULL
      AND lower(btrim(b.name)) = lower(raw)
    LIMIT 1;
    RETURN found;
  END IF;
  IF p_default_branch_id IS NULL THEN
    RETURN NULL;
  END IF;
  SELECT b.id INTO found
  FROM public.branches b
  WHERE b.company_id = p_company_id
    AND b.archived_at IS NULL
    AND b.id = p_default_branch_id;
  RETURN found;
END;
$$;

CREATE OR REPLACE FUNCTION public.preview_import(
  p_company_id uuid,
  p_rows jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  errors jsonb := '[]'::jsonb;
  r jsonb;
  i integer := 0;
  active_count integer;
  incoming integer := 0;
  seen text[] := ARRAY[]::text[];
  code text;
  branch uuid;
  dept uuid;
  dept_branch uuid;
  p_default_branch_id uuid := NULL;
BEGIN
  SELECT count(*) INTO active_count FROM public.employees WHERE company_id = p_company_id AND archived_at IS NULL;
  FOR r IN SELECT value FROM jsonb_array_elements(p_rows) LOOP
    i := i + 1;
    incoming := incoming + 1;
    IF length(btrim(coalesce(r->>'name', ''))) = 0 THEN
      errors := errors || jsonb_build_object('row', i, 'error', 'name_required');
    END IF;
    code := nullif(btrim(coalesce(r->>'employee_code', '')), '');
    IF code IS NOT NULL THEN
      IF code = ANY (seen) THEN
        errors := errors || jsonb_build_object('row', i, 'error', 'duplicate_in_file');
      ELSE
        seen := seen || code;
      END IF;
      IF EXISTS (SELECT 1 FROM public.employees e WHERE e.employee_code = code) THEN
        errors := errors || jsonb_build_object('row', i, 'error', 'employee_code_taken');
      END IF;
    END IF;
    branch := private.resolve_import_branch(p_company_id, r, p_default_branch_id);
    IF branch IS NULL THEN
      errors := errors || jsonb_build_object('row', i, 'error', 'branch_required');
    END IF;
    dept := NULL;
    IF nullif(btrim(coalesce(r->>'department_id', '')), '') IS NOT NULL THEN
      BEGIN
        dept := (r->>'department_id')::uuid;
      EXCEPTION WHEN invalid_text_representation THEN
        dept := NULL;
        errors := errors || jsonb_build_object('row', i, 'error', 'department_invalid');
      END;
    ELSIF nullif(btrim(coalesce(r->>'department_name', r->>'department', '')), '') IS NOT NULL THEN
      SELECT d.id INTO dept
      FROM public.departments d
      WHERE d.company_id = p_company_id
        AND d.archived_at IS NULL
        AND lower(btrim(d.name)) = lower(btrim(coalesce(r->>'department_name', r->>'department')))
        AND (branch IS NULL OR d.branch_id = branch)
      LIMIT 1;
      IF dept IS NULL THEN
        errors := errors || jsonb_build_object('row', i, 'error', 'department_mismatch');
      END IF;
    END IF;
    IF dept IS NOT NULL THEN
      SELECT d.branch_id INTO dept_branch
      FROM public.departments d
      WHERE d.company_id = p_company_id AND d.id = dept AND d.archived_at IS NULL;
      IF dept_branch IS NULL OR (branch IS NOT NULL AND dept_branch IS DISTINCT FROM branch) THEN
        errors := errors || jsonb_build_object('row', i, 'error', 'department_mismatch');
      END IF;
    END IF;
  END LOOP;
  IF active_count + incoming > 100 THEN
    errors := errors || jsonb_build_object('row', 0, 'error', 'active_employee_cap');
  END IF;
  RETURN jsonb_build_object(
    'ok', errors = '[]'::jsonb,
    'errors', errors,
    'preview_key', md5(p_rows::text || p_company_id::text || coalesce(p_default_branch_id::text, ''))
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.commit_import(
  p_company_id uuid,
  p_rows jsonb,
  p_preview_key text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  preview jsonb;
  r jsonb;
  created jsonb := '[]'::jsonb;
  one jsonb;
  resolved jsonb;
  branch uuid;
  dept uuid;
  p_default_branch_id uuid := NULL;
BEGIN
  preview := public.preview_import(p_company_id, p_rows);
  IF preview->>'preview_key' IS DISTINCT FROM p_preview_key OR (preview->>'ok')::boolean IS NOT TRUE THEN
    RETURN preview;
  END IF;
  FOR r IN SELECT value FROM jsonb_array_elements(p_rows) LOOP
    branch := private.resolve_import_branch(p_company_id, r, p_default_branch_id);
    resolved := r || jsonb_build_object('branch_id', branch);
    dept := NULL;
    IF nullif(btrim(coalesce(resolved->>'department_id', '')), '') IS NOT NULL THEN
      dept := (resolved->>'department_id')::uuid;
    ELSIF nullif(btrim(coalesce(resolved->>'department_name', resolved->>'department', '')), '') IS NOT NULL THEN
      SELECT d.id INTO dept
      FROM public.departments d
      WHERE d.company_id = p_company_id
        AND d.branch_id = branch
        AND d.archived_at IS NULL
        AND lower(btrim(d.name)) = lower(btrim(coalesce(r->>'department_name', r->>'department')))
      LIMIT 1;
    END IF;
    IF dept IS NOT NULL THEN
      resolved := resolved || jsonb_build_object('department_id', dept);
    END IF;
    one := public.save_employee(p_company_id, resolved, NULL);
    created := created || (one - 'pin');
  END LOOP;
  RETURN jsonb_build_object('ok', true, 'created', created);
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
  first_id uuid;
  v_from date := coalesce((p_payload->>'from_on')::date, (p_payload->>'workday')::date);
  v_to date := coalesce((p_payload->>'to_on')::date, (p_payload->>'workday')::date);
  v_workday date;
  v_branch uuid := (p_payload->>'branch_id')::uuid;
  v_employee uuid := (p_payload->>'employee_id')::uuid;
  day_branch uuid;
  rec record;
  sh public.shift_instances%ROWTYPE;
BEGIN
  IF v_from IS NULL OR v_to IS NULL OR v_to < v_from THEN
    RAISE EXCEPTION 'invalid_range' USING ERRCODE = 'P0001';
  END IF;

  v_workday := v_from;
  WHILE v_workday <= v_to LOOP
    day_branch := v_branch;
    IF day_branch IS NULL AND v_employee IS NOT NULL THEN
      SELECT a.branch_id INTO day_branch FROM public.assignments a
      WHERE a.company_id = p_company_id AND a.employee_id = v_employee AND a.active_dates @> v_workday
      LIMIT 1;
    END IF;
    IF p_payload->>'kind' = 'mission'
       AND private.exception_conflicts_mission(p_company_id, v_employee, day_branch, v_workday)
       AND coalesce((p_payload->>'resolve_conflict')::boolean, false) IS NOT TRUE THEN
      RAISE EXCEPTION 'mission_conflict' USING ERRCODE = 'P0001';
    END IF;
    v_workday := v_workday + 1;
  END LOOP;

  v_workday := v_from;
  WHILE v_workday <= v_to LOOP
    day_branch := v_branch;
    IF day_branch IS NULL AND v_employee IS NOT NULL THEN
      SELECT a.branch_id INTO day_branch FROM public.assignments a
      WHERE a.company_id = p_company_id AND a.employee_id = v_employee AND a.active_dates @> v_workday
      LIMIT 1;
    END IF;
    IF day_branch IS NULL THEN
      FOR rec IN SELECT b.id FROM public.branches b WHERE b.company_id = p_company_id AND b.archived_at IS NULL LOOP
        PERFORM private.lock_branch_month(p_company_id, rec.id, v_workday, NULL);
      END LOOP;
    ELSE
      PERFORM private.lock_branch_month(p_company_id, day_branch, v_workday, NULL);
    END IF;
    INSERT INTO public.exceptions (
      company_id, branch_id, employee_id, workday, kind, shift_override, reason
    ) VALUES (
      p_company_id, (p_payload->>'branch_id')::uuid, v_employee, v_workday,
      p_payload->>'kind', p_payload->'shift_override', p_payload->>'reason'
    ) RETURNING id INTO new_id;
    first_id := coalesce(first_id, new_id);
    IF day_branch IS NULL THEN
      FOR rec IN SELECT b.id FROM public.branches b WHERE b.company_id = p_company_id AND b.archived_at IS NULL LOOP
        PERFORM private.bump_period(p_company_id, rec.id, v_workday);
      END LOOP;
    ELSE
      PERFORM private.bump_period(p_company_id, day_branch, v_workday);
    END IF;
    FOR sh IN
      SELECT * FROM public.shift_instances
      WHERE company_id = p_company_id
        AND workday = v_workday
        AND (v_employee IS NULL OR employee_id = v_employee)
        AND (day_branch IS NULL OR branch_id = day_branch)
    LOOP
      PERFORM private.reclassify_open_shift(p_company_id, sh.id);
      IF private.day_is_due(sh, v_workday) THEN
        PERFORM private.rebuild_shift(p_company_id, sh.id);
      END IF;
    END LOOP;
    v_workday := v_workday + 1;
  END LOOP;
  PERFORM private.append_audit(p_company_id, uid, 'exception', first_id::text, 'save', p_payload->>'reason', NULL, p_payload);
  RETURN jsonb_build_object('id', first_id);
END;
$$;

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
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  cur public.assignments%ROWTYPE;
  tid uuid;
  month_cursor date;
  last_month date;
  today date := private.cairo_date(now());
  affect_from date;
BEGIN
  affect_from := CASE WHEN p_kind = 'terminate' THEN today ELSE p_effective_on END;
  SELECT * INTO cur FROM public.assignments
  WHERE company_id = p_company_id AND employee_id = p_employee_id
    AND active_dates @> (affect_from - 1)
  ORDER BY lower(active_dates) DESC LIMIT 1;
  month_cursor := date_trunc('month', affect_from)::date;
  last_month := date_trunc('month', today)::date;
  IF last_month < month_cursor THEN
    last_month := month_cursor;
  END IF;
  WHILE month_cursor <= last_month LOOP
    IF EXISTS (
      SELECT 1 FROM public.branch_periods bp
      WHERE bp.company_id = p_company_id
        AND bp.month_start = month_cursor
        AND bp.state = 'closed'
        AND (
          bp.branch_id = cur.branch_id
          OR (p_to_branch_id IS NOT NULL AND bp.branch_id = p_to_branch_id)
        )
    ) THEN
      RAISE EXCEPTION 'period_closed' USING ERRCODE = 'P0001';
    END IF;
    month_cursor := (month_cursor + interval '1 month')::date;
  END LOOP;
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

CREATE OR REPLACE FUNCTION public.check_close(p_company_id uuid, p_branch_id uuid, p_month_start date)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  blockers jsonb := '[]'::jsonb;
  rec record;
  asg public.assignments%ROWTYPE;
  sched public.schedule_versions%ROWTYPE;
  cls record;
  d date;
  month_end date := (p_month_start + interval '1 month')::date;
  start_at timestamptz;
  end_at timestamptz;
  per public.branch_periods%ROWTYPE;
BEGIN
  PERFORM private.ensure_period(p_company_id, p_branch_id, p_month_start);
  SELECT * INTO per FROM public.branch_periods
  WHERE company_id = p_company_id AND branch_id = p_branch_id AND month_start = p_month_start;

  IF per.state = 'closed' THEN
    blockers := blockers || jsonb_build_object('reason', 'already_closed');
  END IF;

  FOR asg IN
    SELECT * FROM public.assignments
    WHERE company_id = p_company_id AND branch_id = p_branch_id
      AND active_dates && daterange(p_month_start, month_end, '[)')
  LOOP
    d := greatest(p_month_start, lower(asg.active_dates));
    WHILE d < month_end AND (upper(asg.active_dates) IS NULL OR d < upper(asg.active_dates)) LOOP
      sched := private.resolve_schedule(p_company_id, asg.employee_id, p_branch_id, d);
      IF sched.id IS NULL THEN
        IF d < private.cairo_date(now()) THEN
          blockers := blockers || jsonb_build_object(
            'workday', d, 'employee_id', asg.employee_id, 'reason', 'missing_schedule'
          );
        END IF;
      ELSE
        SELECT * INTO cls FROM private.classify_day(p_company_id, asg.employee_id, p_branch_id, d, sched.week_pattern);
        IF cls.start_local IS NOT NULL AND cls.end_local IS NOT NULL THEN
          start_at := private.cairo_ts(d, cls.start_local);
          IF cls.end_local <= cls.start_local THEN
            end_at := private.cairo_ts(d + 1, cls.end_local);
          ELSE
            end_at := private.cairo_ts(d, cls.end_local);
          END IF;
          IF end_at > now() THEN
            blockers := blockers || jsonb_build_object('workday', d, 'reason', 'shift_not_ended');
          ELSIF NOT EXISTS (
            SELECT 1 FROM public.operational_days od
            WHERE od.company_id = p_company_id AND od.employee_id = asg.employee_id AND od.workday = d
          ) THEN
            blockers := blockers || jsonb_build_object('workday', d, 'reason', 'due_day_missing');
          END IF;
        ELSIF d < private.cairo_date(now()) AND NOT EXISTS (
          SELECT 1 FROM public.operational_days od
          WHERE od.company_id = p_company_id AND od.employee_id = asg.employee_id AND od.workday = d
        ) THEN
          blockers := blockers || jsonb_build_object('workday', d, 'reason', 'due_day_missing');
        END IF;
      END IF;
      d := d + 1;
    END LOOP;
  END LOOP;

  FOR rec IN
    SELECT s.id, s.workday, s.ends_at
    FROM public.shift_instances s
    WHERE s.company_id = p_company_id AND s.branch_id = p_branch_id
      AND date_trunc('month', s.workday)::date = p_month_start
  LOOP
    IF rec.ends_at IS NOT NULL AND rec.ends_at > now() THEN
      blockers := blockers || jsonb_build_object('shift_id', rec.id, 'reason', 'shift_not_ended');
    ELSIF NOT EXISTS (
      SELECT 1 FROM public.operational_days od
      WHERE od.company_id = p_company_id AND od.shift_id = rec.id
    ) THEN
      blockers := blockers || jsonb_build_object('shift_id', rec.id, 'reason', 'due_day_missing');
    END IF;
  END LOOP;
  FOR rec IN
    SELECT i.id, i.shift_id, i.state
    FROM public.intervals i
    JOIN public.shift_instances s ON s.company_id = i.company_id AND s.id = i.shift_id
    WHERE i.company_id = p_company_id AND s.branch_id = p_branch_id
      AND date_trunc('month', s.workday)::date = p_month_start
      AND i.state IN ('open', 'missing_in', 'missing_out')
  LOOP
    blockers := blockers || jsonb_build_object('interval_id', rec.id, 'reason', rec.state);
  END LOOP;
  FOR rec IN
    SELECT r.id
    FROM public.reviews r
    JOIN public.shift_instances s ON s.company_id = r.company_id AND s.id = r.shift_id
    WHERE r.company_id = p_company_id AND s.branch_id = p_branch_id
      AND date_trunc('month', s.workday)::date = p_month_start
      AND r.status = 'open'
  LOOP
    blockers := blockers || jsonb_build_object('review_id', rec.id, 'reason', 'pending_review');
  END LOOP;
  FOR rec IN
    SELECT od.shift_id, od.workday, od.employee_id
    FROM public.operational_days od
    WHERE od.company_id = p_company_id AND od.branch_id = p_branch_id
      AND date_trunc('month', od.workday)::date = p_month_start
      AND od.partial IS TRUE
  LOOP
    blockers := blockers || jsonb_build_object(
      'shift_id', rec.shift_id, 'workday', rec.workday, 'employee_id', rec.employee_id, 'reason', 'partial'
    );
  END LOOP;
  RETURN jsonb_build_object(
    'ok', blockers = '[]'::jsonb,
    'blockers', blockers,
    'source_version', per.source_version,
    'month_start', p_month_start
  );
END;
$$;

REVOKE ALL ON FUNCTION public.preview_import(uuid,jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.preview_import(uuid,jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.commit_import(uuid,jsonb,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.commit_import(uuid,jsonb,text) TO authenticated;
REVOKE ALL ON FUNCTION public.save_exception(uuid,jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_exception(uuid,jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.change_assignment(uuid, uuid, uuid, date, uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.change_assignment(uuid, uuid, uuid, date, uuid, text) TO authenticated;
REVOKE ALL ON FUNCTION public.check_close(uuid, uuid, date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.check_close(uuid, uuid, date) TO authenticated;
GRANT EXECUTE ON FUNCTION private.compute_metrics(timestamptz,timestamptz,tstzrange[],text,boolean,bigint) TO postgres, service_role;
