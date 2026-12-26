-- Refuse a second close of an already closed branch month.
-- Keep the unique active-closure index as the last line of defense.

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
  RETURN jsonb_build_object(
    'ok', blockers = '[]'::jsonb,
    'blockers', blockers,
    'source_version', per.source_version,
    'month_start', p_month_start
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.close_month(
  p_company_id uuid,
  p_branch_id uuid,
  p_month_start date,
  p_expected_version bigint
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  chk jsonb;
  per public.branch_periods%ROWTYPE;
  rev integer;
  snap jsonb;
  cid uuid;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO per FROM public.branch_periods
  WHERE company_id = p_company_id AND branch_id = p_branch_id AND month_start = p_month_start
  FOR UPDATE;
  IF per.id IS NULL THEN
    RAISE EXCEPTION 'period_missing' USING ERRCODE = 'P0001';
  END IF;
  IF per.state = 'closed' THEN
    RAISE EXCEPTION 'already_closed' USING ERRCODE = 'P0001';
  END IF;
  IF per.source_version IS DISTINCT FROM p_expected_version THEN
    RAISE EXCEPTION 'version_conflict';
  END IF;
  chk := public.check_close(p_company_id, p_branch_id, p_month_start);
  IF (chk->>'ok')::boolean IS NOT TRUE THEN
    RETURN chk;
  END IF;
  SELECT coalesce(max(revision), 0) + 1 INTO rev
  FROM public.closures WHERE company_id = p_company_id AND period_id = per.id;
  SELECT jsonb_build_object(
    'days', coalesce(jsonb_agg(to_jsonb(od)), '[]'::jsonb),
    'employees', count(DISTINCT od.employee_id),
    'punches', (
      SELECT count(*)
      FROM public.punches p
      JOIN public.shift_instances s ON s.company_id = p.company_id AND s.id = p.shift_id
      WHERE p.company_id = p_company_id AND s.branch_id = p_branch_id
        AND date_trunc('month', s.workday)::date = p_month_start
    )
  ) INTO snap
  FROM public.operational_days od
  WHERE od.company_id = p_company_id AND od.branch_id = p_branch_id
    AND date_trunc('month', od.workday)::date = p_month_start;
  INSERT INTO public.closures (company_id, period_id, revision, source_version, closed_by, snapshot)
  VALUES (p_company_id, per.id, rev, per.source_version, uid, snap)
  RETURNING id INTO cid;
  UPDATE public.branch_periods SET state = 'closed' WHERE company_id = p_company_id AND id = per.id;
  PERFORM private.append_audit(p_company_id, uid, 'period', per.id::text, 'close', NULL, NULL, jsonb_build_object('revision', rev));
  RETURN jsonb_build_object('ok', true, 'closure_id', cid, 'revision', rev, 'source_version', per.source_version);
END;
$$;

REVOKE ALL ON FUNCTION public.check_close(uuid, uuid, date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.check_close(uuid, uuid, date) TO authenticated;
REVOKE ALL ON FUNCTION public.close_month(uuid, uuid, date, bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.close_month(uuid, uuid, date, bigint) TO authenticated;
