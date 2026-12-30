-- Store employee schedules as employee scope after resolving the assignment.
-- A matching branch id is accepted as a locator, then discarded so the
-- schedule_versions scope check cannot reject a valid employee save.
-- Forward-only. Do not edit applied migrations 001-041.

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
  payload_branch uuid := NULLIF(p_payload->>'branch_id', '')::uuid;
  emp uuid := NULLIF(p_payload->>'employee_id', '')::uuid;
  stored_branch uuid;
  branch uuid := payload_branch;
  assigned_branch uuid;
  rec record;
  existing public.schedule_versions%ROWTYPE;
  next_start date;
  d date;
  lock_branch uuid;
  lock_end date;
BEGIN
  IF start_on IS NULL THEN
    RAISE EXCEPTION 'invalid_start' USING ERRCODE = 'P0001';
  END IF;
  IF p_payload ? 'employee_id'
     AND jsonb_typeof(p_payload->'employee_id') = 'string'
     AND btrim(p_payload->>'employee_id') = '' THEN
    RAISE EXCEPTION 'employee_required' USING ERRCODE = 'P0001';
  END IF;
  IF p_payload ? 'branch_id'
     AND jsonb_typeof(p_payload->'branch_id') = 'string'
     AND btrim(p_payload->>'branch_id') = '' THEN
    RAISE EXCEPTION 'branch_required' USING ERRCODE = 'P0001';
  END IF;
  IF emp IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.employees e
      WHERE e.company_id = p_company_id AND e.id = emp
    ) THEN
      RAISE EXCEPTION 'employee_scope' USING ERRCODE = 'P0001';
    END IF;
    SELECT a.branch_id INTO assigned_branch
    FROM public.assignments a
    WHERE a.company_id = p_company_id
      AND a.employee_id = emp
      AND a.active_dates @> start_on
    LIMIT 1;
    IF assigned_branch IS NULL THEN
      RAISE EXCEPTION 'employee_unassigned' USING ERRCODE = 'P0001';
    END IF;
    IF payload_branch IS NOT NULL AND payload_branch IS DISTINCT FROM assigned_branch THEN
      RAISE EXCEPTION 'employee_branch_mismatch' USING ERRCODE = 'P0001';
    END IF;
    branch := assigned_branch;
    stored_branch := NULL;
  ELSIF payload_branch IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.branches b
      WHERE b.company_id = p_company_id AND b.id = payload_branch
    ) THEN
      RAISE EXCEPTION 'branch_scope' USING ERRCODE = 'P0001';
    END IF;
    stored_branch := payload_branch;
  ELSE
    stored_branch := NULL;
  END IF;
  lock_branch := branch;

  SELECT min(lower(sv.active_dates)) INTO next_start
  FROM public.schedule_versions sv
  WHERE sv.company_id = p_company_id
    AND (
      (emp IS NOT NULL AND sv.employee_id = emp)
      OR (
        emp IS NULL
        AND sv.employee_id IS NULL
        AND sv.branch_id IS NOT DISTINCT FROM stored_branch
      )
    )
    AND lower(sv.active_dates) > start_on;
  IF end_on IS NULL AND next_start IS NOT NULL THEN
    end_on := next_start;
  END IF;
  IF end_on IS NOT NULL AND next_start IS NOT NULL AND end_on > next_start THEN
    RAISE EXCEPTION 'schedule_conflict' USING ERRCODE = 'P0001';
  END IF;

  FOR existing IN
    SELECT * FROM public.schedule_versions
    WHERE company_id = p_company_id
      AND (
        (emp IS NOT NULL AND employee_id = emp)
        OR (
          emp IS NULL
          AND employee_id IS NULL
          AND branch_id IS NOT DISTINCT FROM stored_branch
        )
      )
      AND active_dates && daterange(start_on, end_on, '[)')
    ORDER BY lower(active_dates)
  LOOP
    IF lower(existing.active_dates) = start_on THEN
      RAISE EXCEPTION 'schedule_conflict' USING ERRCODE = 'P0001';
    END IF;
    IF lower(existing.active_dates) > start_on THEN
      CONTINUE;
    END IF;
    IF upper(existing.active_dates) IS NULL OR upper(existing.active_dates) > start_on THEN
      UPDATE public.schedule_versions
      SET active_dates = daterange(lower(existing.active_dates), start_on, '[)')
      WHERE company_id = p_company_id AND id = existing.id;
    END IF;
  END LOOP;

  IF lock_branch IS NULL THEN
    FOR rec IN SELECT b.id FROM public.branches b WHERE b.company_id = p_company_id AND b.archived_at IS NULL LOOP
      lock_end := private.schedule_lock_end(p_company_id, rec.id, start_on, end_on);
      d := start_on;
      WHILE d < lock_end LOOP
        PERFORM private.lock_branch_month(p_company_id, rec.id, d, NULL);
        d := (date_trunc('month', d) + interval '1 month')::date;
      END LOOP;
    END LOOP;
  ELSE
    lock_end := private.schedule_lock_end(p_company_id, lock_branch, start_on, end_on);
    d := start_on;
    WHILE d < lock_end LOOP
      PERFORM private.lock_branch_month(p_company_id, lock_branch, d, p_expected_version);
      d := (date_trunc('month', d) + interval '1 month')::date;
    END LOOP;
  END IF;

  INSERT INTO public.schedule_versions (
    company_id, branch_id, employee_id, active_dates, week_pattern, timezone
  ) VALUES (
    p_company_id, stored_branch, emp,
    daterange(start_on, end_on, '[)'), p_payload->'week_pattern', 'Africa/Cairo'
  ) RETURNING id INTO new_id;

  IF lock_branch IS NULL THEN
    FOR rec IN SELECT b.id FROM public.branches b WHERE b.company_id = p_company_id AND b.archived_at IS NULL LOOP
      lock_end := private.schedule_lock_end(p_company_id, rec.id, start_on, end_on);
      d := start_on;
      WHILE d < lock_end LOOP
        PERFORM private.bump_period(p_company_id, rec.id, d);
        d := (date_trunc('month', d) + interval '1 month')::date;
      END LOOP;
    END LOOP;
  ELSE
    lock_end := private.schedule_lock_end(p_company_id, lock_branch, start_on, end_on);
    d := start_on;
    WHILE d < lock_end LOOP
      PERFORM private.bump_period(p_company_id, lock_branch, d);
      d := (date_trunc('month', d) + interval '1 month')::date;
    END LOOP;
  END IF;

  FOR rec IN
    SELECT s.id, s.company_id
    FROM public.shift_instances s
    WHERE s.company_id = p_company_id
      AND s.workday >= start_on
      AND (end_on IS NULL OR s.workday < end_on)
      AND (emp IS NULL OR s.employee_id = emp)
      AND (stored_branch IS NULL OR s.branch_id = stored_branch)
      AND NOT private.period_is_closed(s.company_id, s.branch_id, s.workday)
  LOOP
    PERFORM private.reclassify_open_shift(rec.company_id, rec.id);
    PERFORM private.rebuild_shift(rec.company_id, rec.id);
  END LOOP;

  PERFORM private.append_audit(p_company_id, uid, 'schedule', new_id::text, 'save', NULL, NULL, p_payload);
  RETURN jsonb_build_object('id', new_id, 'start_on', start_on, 'end_on', end_on);
END;
$$;

GRANT EXECUTE ON FUNCTION public.save_schedule(uuid, jsonb, integer) TO authenticated;
REVOKE ALL ON FUNCTION public.save_schedule(uuid, jsonb, integer) FROM PUBLIC, anon;
