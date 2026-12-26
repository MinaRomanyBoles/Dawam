-- Pre-merge: missing-schedule close, overtime report fields, schedule/report month scope.
-- Also pair early arrivals with the current shift instead of treating its start as the next shift.
-- Do not rewrite earlier applied migrations.

CREATE OR REPLACE FUNCTION private.next_shift_start(p_company_id uuid, p_employee_id uuid, p_after timestamptz)
RETURNS timestamptz
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  d date := private.cairo_date(p_after);
  i integer;
  asg public.assignments%ROWTYPE;
  sched public.schedule_versions%ROWTYPE;
  cls record;
  start_at timestamptz;
  end_at timestamptz;
  today_start timestamptz;
  prev_end timestamptz;
  assoc_start timestamptz;
  existing timestamptz;
BEGIN
  SELECT * INTO asg
  FROM public.assignments
  WHERE company_id = p_company_id AND employee_id = p_employee_id AND active_dates @> d
  LIMIT 1;
  IF FOUND THEN
    sched := private.resolve_schedule(p_company_id, p_employee_id, asg.branch_id, d);
    IF sched.id IS NOT NULL THEN
      SELECT * INTO cls FROM private.classify_day(p_company_id, p_employee_id, asg.branch_id, d, sched.week_pattern);
      IF cls.start_local IS NOT NULL THEN
        today_start := private.cairo_ts(d, cls.start_local);
      END IF;
    END IF;
  END IF;

  SELECT * INTO asg
  FROM public.assignments
  WHERE company_id = p_company_id AND employee_id = p_employee_id AND active_dates @> (d - 1)
  LIMIT 1;
  IF FOUND THEN
    sched := private.resolve_schedule(p_company_id, p_employee_id, asg.branch_id, d - 1);
    IF sched.id IS NOT NULL THEN
      SELECT * INTO cls FROM private.classify_day(p_company_id, p_employee_id, asg.branch_id, d - 1, sched.week_pattern);
      IF cls.start_local IS NOT NULL AND cls.end_local IS NOT NULL THEN
        IF cls.end_local <= cls.start_local THEN
          prev_end := private.cairo_ts(d, cls.end_local);
        ELSE
          prev_end := private.cairo_ts(d - 1, cls.end_local);
        END IF;
      END IF;
    END IF;
  END IF;

  IF today_start IS NOT NULL AND p_after < today_start AND (prev_end IS NULL OR p_after >= prev_end) THEN
    assoc_start := today_start;
  ELSE
    SELECT max(s.starts_at) INTO assoc_start
    FROM public.shift_instances s
    WHERE s.company_id = p_company_id
      AND s.employee_id = p_employee_id
      AND s.starts_at IS NOT NULL
      AND s.starts_at <= p_after;
    IF assoc_start IS NULL THEN
      assoc_start := p_after;
    END IF;
  END IF;

  SELECT min(s.starts_at) INTO existing
  FROM public.shift_instances s
  WHERE s.company_id = p_company_id
    AND s.employee_id = p_employee_id
    AND s.starts_at IS NOT NULL
    AND s.starts_at > assoc_start;

  FOR i IN 0..14 LOOP
    SELECT * INTO asg
    FROM public.assignments
    WHERE company_id = p_company_id AND employee_id = p_employee_id AND active_dates @> (d + i)
    LIMIT 1;
    IF NOT FOUND THEN
      CONTINUE;
    END IF;
    sched := private.resolve_schedule(p_company_id, p_employee_id, asg.branch_id, d + i);
    IF sched.id IS NULL THEN
      CONTINUE;
    END IF;
    SELECT * INTO cls FROM private.classify_day(p_company_id, p_employee_id, asg.branch_id, d + i, sched.week_pattern);
    IF cls.start_local IS NULL THEN
      CONTINUE;
    END IF;
    start_at := private.cairo_ts(d + i, cls.start_local);
    IF start_at > assoc_start THEN
      IF existing IS NULL OR start_at < existing THEN
        RETURN start_at;
      END IF;
      RETURN existing;
    END IF;
  END LOOP;
  RETURN existing;
END;
$$;

CREATE OR REPLACE FUNCTION private.rebuild_shift(p_company_id uuid, p_shift_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  sh public.shift_instances%ROWTYPE;
  rec record;
  open_entry uuid;
  open_at timestamptz;
  spans tstzrange[] := ARRAY[]::tstzrange[];
  complete boolean := true;
  metrics jsonb;
  deadline timestamptz;
  nxt timestamptz;
  late_decision bigint;
  other_open boolean;
  existing public.operational_days%ROWTYPE;
  old_sig text;
  new_sig text := '';
  old_intervals public.intervals[];
  closed_review uuid;
BEGIN
  SELECT * INTO sh FROM public.shift_instances WHERE company_id = p_company_id AND id = p_shift_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;
  IF private.period_is_closed(p_company_id, sh.branch_id, sh.workday) THEN
    RETURN;
  END IF;

  sh := private.reclassify_open_shift(p_company_id, p_shift_id);
  IF sh.day_kind IS DISTINCT FROM 'missing_schedule' THEN
    FOR rec IN
      SELECT r.id
      FROM public.reviews r
      WHERE r.company_id = p_company_id
        AND r.shift_id = p_shift_id
        AND r.kind = 'missing_schedule'
        AND r.status = 'open'
        AND (private.resolve_schedule(p_company_id, sh.employee_id, sh.branch_id, sh.workday)).id IS NOT NULL
    LOOP
      UPDATE public.reviews
      SET status = 'decided',
          decided_at = now(),
          reason = coalesce(reason, 'resolved_by_schedule')
      WHERE company_id = p_company_id AND id = rec.id
      RETURNING id INTO closed_review;
      PERFORM private.append_audit(
        p_company_id, (SELECT auth.uid()), 'review', closed_review::text, 'resolve',
        'missing_schedule settled', NULL, jsonb_build_object('shift_id', p_shift_id, 'workday', sh.workday)
      );
    END LOOP;
  END IF;
  PERFORM private.settle_stale_open_intervals(p_company_id, sh.employee_id, p_shift_id);

  SELECT coalesce(array_agg(i ORDER BY coalesce(i.started_at, i.ended_at), i.id), ARRAY[]::public.intervals[])
    INTO old_intervals
  FROM public.intervals i
  WHERE i.company_id = p_company_id AND i.shift_id = p_shift_id;

  SELECT coalesce(string_agg(
    coalesce(entry_id::text, '') || ':' || coalesce(exit_id::text, '') || ':' || state || ':' ||
    coalesce(started_at::text, '') || ':' || coalesce(ended_at::text, ''),
    '|' ORDER BY coalesce(started_at, ended_at), id
  ), '') INTO old_sig
  FROM public.intervals
  WHERE company_id = p_company_id AND shift_id = p_shift_id;

  DELETE FROM public.intervals WHERE company_id = p_company_id AND shift_id = p_shift_id;

  FOR rec IN SELECT * FROM private.effective_punches(p_company_id, p_shift_id) LOOP
    IF rec.action = 'IN' THEN
      IF open_entry IS NOT NULL THEN
        INSERT INTO public.intervals (company_id, employee_id, shift_id, entry_id, state, started_at)
        VALUES (p_company_id, sh.employee_id, p_shift_id, open_entry, 'missing_out', open_at);
        complete := false;
        PERFORM private.open_review(p_company_id, p_shift_id, 'missing_out', 'missing_out:' || open_entry::text);
      END IF;
      open_entry := rec.punch_id;
      open_at := rec.occurred_at;
    ELSIF rec.action = 'OUT' THEN
      IF open_entry IS NULL THEN
        INSERT INTO public.intervals (company_id, employee_id, shift_id, exit_id, state, ended_at)
        VALUES (p_company_id, sh.employee_id, p_shift_id, rec.punch_id, 'missing_in', rec.occurred_at);
        complete := false;
        PERFORM private.open_review(p_company_id, p_shift_id, 'missing_in', 'missing_in:' || rec.punch_id::text);
      ELSE
        deadline := open_at + interval '24 hours';
        nxt := private.next_shift_start(p_company_id, sh.employee_id, open_at);
        IF nxt IS NOT NULL AND nxt < deadline THEN
          deadline := nxt;
        END IF;
        IF rec.occurred_at >= deadline THEN
          INSERT INTO public.intervals (company_id, employee_id, shift_id, entry_id, state, started_at)
          VALUES (p_company_id, sh.employee_id, p_shift_id, open_entry, 'missing_out', open_at);
          INSERT INTO public.intervals (company_id, employee_id, shift_id, exit_id, state, ended_at)
          VALUES (p_company_id, sh.employee_id, p_shift_id, rec.punch_id, 'missing_in', rec.occurred_at);
          complete := false;
          PERFORM private.open_review(p_company_id, p_shift_id, 'missing_out', 'missing_out:' || open_entry::text);
          PERFORM private.open_review(p_company_id, p_shift_id, 'missing_in', 'missing_in:' || rec.punch_id::text);
          open_entry := NULL;
          open_at := NULL;
        ELSE
          INSERT INTO public.intervals (company_id, employee_id, shift_id, entry_id, exit_id, state, started_at, ended_at)
          VALUES (p_company_id, sh.employee_id, p_shift_id, open_entry, rec.punch_id, 'complete', open_at, rec.occurred_at);
          spans := spans || tstzrange(open_at, rec.occurred_at, '[)');
          open_entry := NULL;
          open_at := NULL;
        END IF;
      END IF;
    END IF;
  END LOOP;

  IF open_entry IS NOT NULL THEN
    SELECT EXISTS (
      SELECT 1 FROM public.intervals i
      WHERE i.company_id = p_company_id
        AND i.employee_id = sh.employee_id
        AND i.state = 'open'
        AND i.shift_id IS DISTINCT FROM p_shift_id
    ) INTO other_open;
    IF other_open THEN
      INSERT INTO public.intervals (company_id, employee_id, shift_id, entry_id, state, started_at)
      VALUES (p_company_id, sh.employee_id, p_shift_id, open_entry, 'missing_out', open_at);
      PERFORM private.open_review(p_company_id, p_shift_id, 'missing_out', 'missing_out:' || open_entry::text);
    ELSE
      INSERT INTO public.intervals (company_id, employee_id, shift_id, entry_id, state, started_at)
      VALUES (p_company_id, sh.employee_id, p_shift_id, open_entry, 'open', open_at);
    END IF;
    complete := false;
    IF sh.ends_at IS NOT NULL AND now() >= sh.ends_at THEN
      PERFORM private.raise_alert(p_company_id, sh.branch_id, 'missing_out', 'shift_end:' || p_shift_id::text);
      PERFORM private.open_review(p_company_id, p_shift_id, 'missing_out', 'missing_out:' || open_entry::text);
    END IF;
  ELSE
    PERFORM private.resolve_alert(p_company_id, 'shift_end:' || p_shift_id::text);
  END IF;

  UPDATE public.reviews r
  SET status = 'decided',
      decided_at = now(),
      reason = coalesce(r.reason, 'resolved_by_rebuild')
  WHERE r.company_id = p_company_id
    AND r.shift_id = p_shift_id
    AND r.status = 'open'
    AND r.kind IN ('missing_out', 'missing_in')
    AND NOT EXISTS (
      SELECT 1
      FROM public.intervals i
      WHERE i.company_id = r.company_id
        AND i.shift_id = r.shift_id
        AND (
          (r.kind = 'missing_out' AND i.state IN ('missing_out', 'open') AND r.source_key = 'missing_out:' || i.entry_id::text)
          OR (r.kind = 'missing_in' AND i.state = 'missing_in' AND r.source_key = 'missing_in:' || i.exit_id::text)
        )
    );

  IF sh.starts_at IS NOT NULL
     AND EXISTS (
       SELECT 1 FROM public.intervals i
       WHERE i.company_id = p_company_id
         AND i.shift_id = p_shift_id
         AND i.state = 'complete'
         AND i.ended_at <= sh.starts_at
     )
     AND EXISTS (
       SELECT 1 FROM public.intervals i
       WHERE i.company_id = p_company_id
         AND i.shift_id = p_shift_id
         AND i.started_at > sh.starts_at
     )
     AND NOT EXISTS (
       SELECT 1 FROM public.reviews
       WHERE company_id = p_company_id
         AND shift_id = p_shift_id
         AND kind = 'late_manual'
         AND status = 'decided'
     ) THEN
    PERFORM private.open_review(p_company_id, p_shift_id, 'late_manual', 'late_manual:' || p_shift_id::text);
  END IF;

  SELECT (decision->>'late_us')::bigint INTO late_decision
  FROM public.reviews
  WHERE company_id = p_company_id AND shift_id = p_shift_id AND kind = 'late_manual' AND status = 'decided'
  ORDER BY decided_at DESC
  LIMIT 1;

  IF EXISTS (
    SELECT 1 FROM public.reviews
    WHERE company_id = p_company_id AND shift_id = p_shift_id AND kind = 'late_manual' AND status = 'open'
  ) THEN
    complete := false;
  END IF;

  metrics := private.compute_metrics(sh.starts_at, sh.ends_at, spans, sh.day_kind, complete, late_decision);

  SELECT coalesce(string_agg(
    coalesce(entry_id::text, '') || ':' || coalesce(exit_id::text, '') || ':' || state || ':' ||
    coalesce(started_at::text, '') || ':' || coalesce(ended_at::text, ''),
    '|' ORDER BY coalesce(started_at, ended_at), id
  ), '') INTO new_sig
  FROM public.intervals
  WHERE company_id = p_company_id AND shift_id = p_shift_id;

  SELECT * INTO existing
  FROM public.operational_days
  WHERE company_id = p_company_id AND shift_id = p_shift_id;

  IF FOUND
     AND old_sig IS NOT DISTINCT FROM new_sig
     AND existing.status IS NOT DISTINCT FROM metrics->>'status'
     AND existing.partial IS NOT DISTINCT FROM (metrics->>'partial')::boolean
     AND existing.recorded IS NOT DISTINCT FROM (metrics->>'recorded')::bigint
     AND existing.inside IS NOT DISTINCT FROM (metrics->>'inside')::bigint
     AND existing.covered IS NOT DISTINCT FROM (metrics->>'covered')::bigint
     AND existing.before_shift IS NOT DISTINCT FROM (metrics->>'before_shift')::bigint
     AND existing.after_shift IS NOT DISTINCT FROM (metrics->>'after_shift')::bigint
     AND existing.off_day IS NOT DISTINCT FROM (metrics->>'off_day')::bigint
     AND existing.late IS NOT DISTINCT FROM (metrics->>'late')::bigint
     AND existing.early IS NOT DISTINCT FROM (metrics->>'early')::bigint
     AND existing.gap IS NOT DISTINCT FROM (metrics->>'gap')::bigint
     AND existing.shortfall IS NOT DISTINCT FROM (metrics->>'shortfall')::bigint THEN
    DELETE FROM public.intervals WHERE company_id = p_company_id AND shift_id = p_shift_id;
    IF coalesce(array_length(old_intervals, 1), 0) > 0 THEN
      INSERT INTO public.intervals
      SELECT * FROM unnest(old_intervals);
    END IF;
    RETURN;
  END IF;

  INSERT INTO public.operational_days AS od (
    company_id, shift_id, employee_id, branch_id, workday, status, partial,
    recorded, inside, covered, before_shift, after_shift, off_day, late, early, gap, shortfall,
    computed_at, source_version
  ) VALUES (
    p_company_id, p_shift_id, sh.employee_id, sh.branch_id, sh.workday,
    metrics->>'status', (metrics->>'partial')::boolean,
    (metrics->>'recorded')::bigint, (metrics->>'inside')::bigint, (metrics->>'covered')::bigint,
    (metrics->>'before_shift')::bigint, (metrics->>'after_shift')::bigint, (metrics->>'off_day')::bigint,
    (metrics->>'late')::bigint, (metrics->>'early')::bigint, (metrics->>'gap')::bigint, (metrics->>'shortfall')::bigint,
    now(), 1
  )
  ON CONFLICT (company_id, shift_id) DO UPDATE SET
    status = EXCLUDED.status,
    partial = EXCLUDED.partial,
    recorded = EXCLUDED.recorded,
    inside = EXCLUDED.inside,
    covered = EXCLUDED.covered,
    before_shift = EXCLUDED.before_shift,
    after_shift = EXCLUDED.after_shift,
    off_day = EXCLUDED.off_day,
    late = EXCLUDED.late,
    early = EXCLUDED.early,
    gap = EXCLUDED.gap,
    shortfall = EXCLUDED.shortfall,
    computed_at = now(),
    source_version = od.source_version + 1;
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

CREATE OR REPLACE FUNCTION private.schedule_lock_end(
  p_company_id uuid,
  p_branch_id uuid,
  p_start_on date,
  p_end_on date
)
RETURNS date
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  horizon date;
BEGIN
  IF p_end_on IS NOT NULL THEN
    RETURN p_end_on;
  END IF;
  horizon := p_start_on + 1;
  SELECT greatest(
    horizon,
    coalesce((
      SELECT max((bp.month_start + interval '1 month')::date)
      FROM public.branch_periods bp
      WHERE bp.company_id = p_company_id
        AND (p_branch_id IS NULL OR bp.branch_id = p_branch_id)
        AND (bp.month_start + interval '1 month')::date > p_start_on
    ), horizon),
    coalesce((
      SELECT max(s.workday) + 1
      FROM public.shift_instances s
      WHERE s.company_id = p_company_id
        AND (p_branch_id IS NULL OR s.branch_id = p_branch_id)
        AND s.workday >= p_start_on
    ), horizon)
  ) INTO horizon;
  RETURN horizon;
END;
$$;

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
  existing public.schedule_versions%ROWTYPE;
  next_start date;
  d date;
  lock_branch uuid;
  lock_end date;
BEGIN
  IF start_on IS NULL THEN
    RAISE EXCEPTION 'invalid_start' USING ERRCODE = 'P0001';
  END IF;
  IF branch IS NULL AND emp IS NOT NULL THEN
    SELECT a.branch_id INTO branch FROM public.assignments a
    WHERE a.company_id = p_company_id AND a.employee_id = emp AND a.active_dates @> start_on
    LIMIT 1;
  END IF;
  lock_branch := branch;

  SELECT min(lower(sv.active_dates)) INTO next_start
  FROM public.schedule_versions sv
  WHERE sv.company_id = p_company_id
    AND sv.branch_id IS NOT DISTINCT FROM (p_payload->>'branch_id')::uuid
    AND sv.employee_id IS NOT DISTINCT FROM emp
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
      AND branch_id IS NOT DISTINCT FROM (p_payload->>'branch_id')::uuid
      AND employee_id IS NOT DISTINCT FROM emp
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
    p_company_id, (p_payload->>'branch_id')::uuid, emp,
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
      AND ((p_payload->>'branch_id') IS NULL OR s.branch_id = (p_payload->>'branch_id')::uuid)
      AND NOT private.period_is_closed(s.company_id, s.branch_id, s.workday)
  LOOP
    PERFORM private.reclassify_open_shift(rec.company_id, rec.id);
    PERFORM private.rebuild_shift(rec.company_id, rec.id);
  END LOOP;

  PERFORM private.append_audit(p_company_id, uid, 'schedule', new_id::text, 'save', NULL, NULL, p_payload);
  RETURN jsonb_build_object('id', new_id, 'start_on', start_on, 'end_on', end_on);
END;
$$;

CREATE OR REPLACE FUNCTION private.report_source_versions(p_company_id uuid, p_filters jsonb)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  versions jsonb;
  from_d date := NULLIF(p_filters->>'from', '')::date;
  to_d date := NULLIF(p_filters->>'to', '')::date;
BEGIN
  SELECT coalesce(jsonb_object_agg(bp.branch_id::text || ':' || bp.month_start::text, bp.source_version), '{}'::jsonb)
    INTO versions
  FROM public.branch_periods bp
  WHERE bp.company_id = p_company_id
    AND (p_filters->>'branch_id' IS NULL OR bp.branch_id = (p_filters->>'branch_id')::uuid)
    AND (from_d IS NULL OR (bp.month_start + interval '1 month')::date > from_d)
    AND (to_d IS NULL OR bp.month_start <= to_d);
  RETURN versions;
END;
$$;

CREATE OR REPLACE FUNCTION private.report_is_stale(p_run public.report_runs)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  current_versions jsonb;
  stored_versions jsonb;
  from_d date := NULLIF(p_run.filters->>'from', '')::date;
  to_d date := NULLIF(p_run.filters->>'to', '')::date;
BEGIN
  current_versions := private.report_source_versions(p_run.company_id, p_run.filters);
  SELECT coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
    INTO stored_versions
  FROM jsonb_each(coalesce(p_run.source_versions, '{}'::jsonb)) e
  WHERE (
      from_d IS NULL
      OR ((split_part(e.key, ':', 2)::date + interval '1 month')::date > from_d)
    )
    AND (
      to_d IS NULL
      OR split_part(e.key, ':', 2)::date <= to_d
    );
  RETURN stored_versions IS DISTINCT FROM current_versions;
END;
$$;

CREATE OR REPLACE FUNCTION public.refresh_report(
  p_company_id uuid,
  p_report_type text,
  p_filters jsonb,
  p_request_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  run_id uuid;
  n integer := 0;
  versions jsonb;
  rec record;
  kind text := CASE WHEN p_report_type IN ('movements', 'punches') THEN 'punches' ELSE p_report_type END;
  fk text := private.filter_key(kind, coalesce(p_filters, '{}'::jsonb) - 'kind');
  branch_filter uuid;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (SELECT 1 FROM public.report_runs WHERE company_id = p_company_id AND request_id = p_request_id AND status = 'success') THEN
    RETURN public.read_last_report(p_company_id, kind, coalesce(p_filters, '{}'::jsonb) - 'kind');
  END IF;

  BEGIN
    IF p_filters->>'branch_id' IS NOT NULL THEN
      branch_filter := (p_filters->>'branch_id')::uuid;
    END IF;
    IF p_filters->>'employee_id' IS NOT NULL THEN
      PERFORM (p_filters->>'employee_id')::uuid;
    END IF;
    IF p_filters->>'department_id' IS NOT NULL THEN
      PERFORM (p_filters->>'department_id')::uuid;
    END IF;

    versions := private.report_source_versions(p_company_id, coalesce(p_filters, '{}'::jsonb));

    INSERT INTO public.report_runs (
      company_id, report_type, filters, filter_key, source_versions, initiated_by, request_id, status
    ) VALUES (
      p_company_id, kind, coalesce(p_filters, '{}'::jsonb) - 'kind', fk, versions, uid, p_request_id, 'success'
    ) RETURNING id INTO run_id;

    IF kind = 'punches' THEN
      FOR rec IN
        SELECT ep.punch_id, e.employee_code, e.name, ep.action, ep.occurred_at, ep.source, ep.workday
        FROM private.effective_report_punches(p_company_id) ep
        JOIN public.employees e ON e.company_id = p_company_id AND e.id = ep.employee_id
        LEFT JOIN public.assignments a ON a.company_id = p_company_id AND a.id = ep.assignment_id
        WHERE (p_filters->>'branch_id' IS NULL OR ep.branch_id = (p_filters->>'branch_id')::uuid)
          AND (p_filters->>'employee_id' IS NULL OR ep.employee_id = (p_filters->>'employee_id')::uuid)
          AND (p_filters->>'department_id' IS NULL OR a.department_id = (p_filters->>'department_id')::uuid)
          AND (p_filters->>'from' IS NULL OR coalesce(ep.workday, private.cairo_date(ep.occurred_at)) >= (p_filters->>'from')::date)
          AND (p_filters->>'to' IS NULL OR coalesce(ep.workday, private.cairo_date(ep.occurred_at)) <= (p_filters->>'to')::date)
          AND (p_filters->>'status' IS NULL OR ep.action = p_filters->>'status')
        ORDER BY ep.occurred_at, CASE ep.action WHEN 'IN' THEN 0 ELSE 1 END, ep.punch_id
      LOOP
        n := n + 1;
        INSERT INTO public.report_rows (company_id, run_id, row_no, row_kind, payload)
        VALUES (p_company_id, run_id, n, 'punch', jsonb_build_object(
          'punch_id', rec.punch_id, 'employee_code', rec.employee_code, 'name', rec.name,
          'action', rec.action, 'occurred_at', rec.occurred_at, 'source', rec.source,
          'workday', rec.workday
        ));
      END LOOP;
    ELSIF kind = 'summary' THEN
      FOR rec IN
        SELECT e.employee_code, e.name,
               coalesce(sum(od.recorded), 0) AS recorded,
               coalesce(sum(od.late), 0) AS late,
               coalesce(sum(od.gap), 0) AS gap,
               coalesce(sum(od.shortfall), 0) AS shortfall,
               coalesce(sum(od.before_shift), 0) AS before_shift,
               coalesce(sum(od.after_shift), 0) AS after_shift,
               coalesce(sum(od.off_day), 0) AS off_day
        FROM public.operational_days od
        JOIN public.employees e ON e.company_id = od.company_id AND e.id = od.employee_id
        LEFT JOIN public.assignments a ON a.company_id = od.company_id AND a.employee_id = od.employee_id AND a.active_dates @> od.workday
        WHERE od.company_id = p_company_id
          AND (p_filters->>'branch_id' IS NULL OR od.branch_id = (p_filters->>'branch_id')::uuid)
          AND (p_filters->>'employee_id' IS NULL OR od.employee_id = (p_filters->>'employee_id')::uuid)
          AND (p_filters->>'department_id' IS NULL OR a.department_id = (p_filters->>'department_id')::uuid)
          AND (p_filters->>'from' IS NULL OR od.workday >= (p_filters->>'from')::date)
          AND (p_filters->>'to' IS NULL OR od.workday <= (p_filters->>'to')::date)
          AND (p_filters->>'status' IS NULL OR od.status = p_filters->>'status')
        GROUP BY e.employee_code, e.name
        ORDER BY e.employee_code
      LOOP
        n := n + 1;
        INSERT INTO public.report_rows (company_id, run_id, row_no, row_kind, payload)
        VALUES (p_company_id, run_id, n, 'summary', jsonb_build_object(
          'employee_code', rec.employee_code, 'name', rec.name,
          'recorded', rec.recorded, 'late', rec.late, 'gap', rec.gap,
          'shortfall', rec.shortfall, 'before_shift', rec.before_shift,
          'after_shift', rec.after_shift, 'off_day', rec.off_day
        ));
      END LOOP;
    ELSE
      FOR rec IN
        SELECT od.*, e.employee_code, e.name
        FROM public.operational_days od
        JOIN public.employees e ON e.company_id = od.company_id AND e.id = od.employee_id
        LEFT JOIN public.assignments a ON a.company_id = od.company_id AND a.employee_id = od.employee_id AND a.active_dates @> od.workday
        WHERE od.company_id = p_company_id
          AND (p_filters->>'branch_id' IS NULL OR od.branch_id = (p_filters->>'branch_id')::uuid)
          AND (p_filters->>'employee_id' IS NULL OR od.employee_id = (p_filters->>'employee_id')::uuid)
          AND (p_filters->>'department_id' IS NULL OR a.department_id = (p_filters->>'department_id')::uuid)
          AND (p_filters->>'from' IS NULL OR od.workday >= (p_filters->>'from')::date)
          AND (p_filters->>'to' IS NULL OR od.workday <= (p_filters->>'to')::date)
          AND (p_filters->>'status' IS NULL OR od.status = p_filters->>'status')
        ORDER BY od.workday, e.employee_code, od.shift_id
      LOOP
        n := n + 1;
        INSERT INTO public.report_rows (company_id, run_id, row_no, row_kind, payload)
        VALUES (p_company_id, run_id, n, 'day', jsonb_build_object(
          'employee_code', rec.employee_code, 'name', rec.name, 'workday', rec.workday,
          'status', rec.status, 'partial', rec.partial, 'recorded', rec.recorded,
          'inside', rec.inside, 'shortfall', rec.shortfall, 'late', rec.late, 'early', rec.early, 'gap', rec.gap,
          'before_shift', rec.before_shift, 'after_shift', rec.after_shift, 'off_day', rec.off_day
        ));
      END LOOP;
    END IF;

    UPDATE public.report_runs SET row_count = n, calculated_at = now() WHERE company_id = p_company_id AND id = run_id;
    RETURN jsonb_build_object('ok', true, 'run_id', run_id, 'row_count', n, 'calculated_at', now());
  EXCEPTION WHEN OTHERS THEN
    RETURN jsonb_build_object('ok', false, 'error', 'refresh_failed', 'kept_previous', true);
  END;
END;
$$;

CREATE OR REPLACE FUNCTION public.export_csv(p_company_id uuid, p_run_id uuid, p_filters jsonb)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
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
    cols := ARRAY['employee_code', 'name', 'recorded', 'late', 'gap', 'shortfall', 'before_shift', 'after_shift', 'off_day'];
  ELSE
    cols := ARRAY['employee_code', 'name', 'workday', 'status', 'partial', 'recorded', 'inside', 'shortfall', 'late', 'early', 'gap', 'before_shift', 'after_shift', 'off_day'];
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
REVOKE ALL ON FUNCTION public.save_schedule(uuid, jsonb, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.check_close(uuid, uuid, date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.refresh_report(uuid, text, jsonb, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.export_csv(uuid, uuid, jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.export_csv(uuid, uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.next_shift_start(uuid, uuid, timestamptz) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.rebuild_shift(uuid, uuid) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.schedule_lock_end(uuid, uuid, date, date) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.report_source_versions(uuid, jsonb) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.report_is_stale(public.report_runs) TO postgres, service_role;
REVOKE ALL ON FUNCTION private.schedule_lock_end(uuid, uuid, date, date) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.report_source_versions(uuid, jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.next_shift_start(uuid, uuid, timestamptz) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.rebuild_shift(uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.report_is_stale(public.report_runs) FROM PUBLIC, anon, authenticated;
