-- Forward recheck for remaining PR #1 data, recovery, reports, and CSV defects.
-- Do not rewrite earlier applied migrations.

ALTER TABLE private.manual_punch_requests
  ADD COLUMN IF NOT EXISTS employee_id uuid,
  ADD COLUMN IF NOT EXISTS shift_id uuid,
  ADD COLUMN IF NOT EXISTS action text,
  ADD COLUMN IF NOT EXISTS occurred_at timestamptz,
  ADD COLUMN IF NOT EXISTS expected_version integer,
  ADD COLUMN IF NOT EXISTS reason text;

CREATE OR REPLACE FUNCTION private.classify_day(
  p_company_id uuid,
  p_employee_id uuid,
  p_branch_id uuid,
  p_day date,
  p_pattern jsonb
)
RETURNS TABLE (day_kind text, start_local time, end_local time, snapshot jsonb)
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  ex record;
  dayj jsonb;
BEGIN
  SELECT e.kind, e.shift_override, e.reason, e.id
    INTO ex
  FROM public.exceptions e
  WHERE e.company_id = p_company_id
    AND e.workday = p_day
    AND e.kind = 'holiday'
    AND (
      e.employee_id = p_employee_id
      OR (e.employee_id IS NULL AND e.branch_id = p_branch_id)
      OR (e.employee_id IS NULL AND e.branch_id IS NULL)
    )
  ORDER BY CASE WHEN e.employee_id IS NOT NULL THEN 0 WHEN e.branch_id IS NOT NULL THEN 1 ELSE 2 END
  LIMIT 1;
  IF FOUND THEN
    day_kind := 'holiday';
    start_local := NULL;
    end_local := NULL;
    snapshot := jsonb_build_object('exception_id', ex.id, 'kind', 'holiday', 'reason', ex.reason);
    RETURN NEXT;
    RETURN;
  END IF;

  SELECT e.kind, e.shift_override, e.reason, e.id
    INTO ex
  FROM public.exceptions e
  WHERE e.company_id = p_company_id
    AND e.workday = p_day
    AND e.kind = 'rest'
    AND (
      e.employee_id = p_employee_id
      OR (e.employee_id IS NULL AND e.branch_id = p_branch_id)
      OR (e.employee_id IS NULL AND e.branch_id IS NULL)
    )
  ORDER BY CASE WHEN e.employee_id IS NOT NULL THEN 0 WHEN e.branch_id IS NOT NULL THEN 1 ELSE 2 END
  LIMIT 1;
  IF FOUND THEN
    day_kind := 'rest';
    start_local := NULL;
    end_local := NULL;
    snapshot := jsonb_build_object('exception_id', ex.id, 'kind', 'rest', 'reason', ex.reason);
    RETURN NEXT;
    RETURN;
  END IF;

  dayj := private.pattern_day(p_pattern, p_day);
  IF dayj IS NULL OR dayj = 'null'::jsonb THEN
    day_kind := 'rest';
    start_local := NULL;
    end_local := NULL;
    snapshot := jsonb_build_object('source', 'week_pattern', 'rest', true);
    RETURN NEXT;
    RETURN;
  END IF;

  SELECT e.kind, e.shift_override, e.reason, e.id
    INTO ex
  FROM public.exceptions e
  WHERE e.company_id = p_company_id
    AND e.workday = p_day
    AND (
      e.employee_id = p_employee_id
      OR (e.employee_id IS NULL AND e.branch_id = p_branch_id)
      OR (e.employee_id IS NULL AND e.branch_id IS NULL)
    )
  ORDER BY
    CASE e.kind
      WHEN 'leave' THEN 1
      WHEN 'exempt' THEN 2
      WHEN 'mission' THEN 3
      WHEN 'shift' THEN 4
      ELSE 9
    END,
    CASE WHEN e.employee_id IS NOT NULL THEN 0 WHEN e.branch_id IS NOT NULL THEN 1 ELSE 2 END
  LIMIT 1;

  IF FOUND AND ex.kind IN ('leave', 'exempt', 'mission') THEN
    day_kind := ex.kind;
    start_local := (dayj->>'start')::time;
    end_local := (dayj->>'end')::time;
    snapshot := jsonb_build_object('exception_id', ex.id, 'kind', ex.kind, 'reason', ex.reason);
    IF ex.kind = 'mission' AND ex.shift_override IS NOT NULL THEN
      start_local := (ex.shift_override->>'start')::time;
      end_local := (ex.shift_override->>'end')::time;
    END IF;
    IF ex.kind IN ('leave', 'exempt') THEN
      start_local := NULL;
      end_local := NULL;
    END IF;
    RETURN NEXT;
    RETURN;
  END IF;

  IF FOUND AND ex.kind = 'shift' AND ex.shift_override IS NOT NULL THEN
    day_kind := 'work';
    start_local := (ex.shift_override->>'start')::time;
    end_local := (ex.shift_override->>'end')::time;
    snapshot := jsonb_build_object('exception_id', ex.id, 'kind', 'shift');
    RETURN NEXT;
    RETURN;
  END IF;

  day_kind := 'work';
  start_local := (dayj->>'start')::time;
  end_local := (dayj->>'end')::time;
  snapshot := jsonb_build_object('source', 'week_pattern', 'day', dayj);
  RETURN NEXT;
END;
$$;

CREATE OR REPLACE FUNCTION private.period_is_closed(
  p_company_id uuid,
  p_branch_id uuid,
  p_day date
)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.branch_periods
    WHERE company_id = p_company_id
      AND branch_id = p_branch_id
      AND month_start = date_trunc('month', p_day)::date
      AND state = 'closed'
  );
$$;

CREATE OR REPLACE FUNCTION private.apply_shift_window(
  p_day date,
  p_start time,
  p_end time,
  OUT start_at timestamptz,
  OUT end_at timestamptz
)
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
BEGIN
  IF p_start IS NULL OR p_end IS NULL THEN
    start_at := NULL;
    end_at := NULL;
    RETURN;
  END IF;
  start_at := private.cairo_ts(p_day, p_start);
  IF p_end <= p_start THEN
    end_at := private.cairo_ts(p_day + 1, p_end);
  ELSE
    end_at := private.cairo_ts(p_day, p_end);
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION private.reclassify_open_shift(
  p_company_id uuid,
  p_shift_id uuid
)
RETURNS public.shift_instances
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  sh public.shift_instances%ROWTYPE;
  sched public.schedule_versions%ROWTYPE;
  cls record;
  win record;
BEGIN
  SELECT * INTO sh FROM public.shift_instances
  WHERE company_id = p_company_id AND id = p_shift_id;
  IF NOT FOUND THEN
    RETURN sh;
  END IF;
  IF private.period_is_closed(p_company_id, sh.branch_id, sh.workday) THEN
    RETURN sh;
  END IF;
  sched := private.resolve_schedule(p_company_id, sh.employee_id, sh.branch_id, sh.workday);
  IF sched.id IS NULL THEN
    RETURN sh;
  END IF;
  SELECT * INTO cls FROM private.classify_day(
    p_company_id, sh.employee_id, sh.branch_id, sh.workday, sched.week_pattern
  );
  SELECT * INTO win FROM private.apply_shift_window(sh.workday, cls.start_local, cls.end_local);
  IF sh.day_kind IS DISTINCT FROM cls.day_kind
     OR sh.starts_at IS DISTINCT FROM win.start_at
     OR sh.ends_at IS DISTINCT FROM win.end_at
     OR sh.schedule_id IS DISTINCT FROM sched.id THEN
    UPDATE public.shift_instances
    SET day_kind = cls.day_kind,
        starts_at = win.start_at,
        ends_at = win.end_at,
        schedule_id = sched.id,
        rule_snapshot = cls.snapshot
    WHERE company_id = p_company_id AND id = p_shift_id
    RETURNING * INTO sh;
  END IF;
  RETURN sh;
END;
$$;

CREATE OR REPLACE FUNCTION private.ensure_shift(
  p_company_id uuid,
  p_employee_id uuid,
  p_at timestamptz
)
RETURNS public.shift_instances
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  cairo_today date := private.cairo_date(p_at);
  cand date;
  asg public.assignments%ROWTYPE;
  sh public.shift_instances%ROWTYPE;
  sched public.schedule_versions%ROWTYPE;
  cls record;
  win record;
  chosen public.shift_instances%ROWTYPE;
BEGIN
  FOREACH cand IN ARRAY ARRAY[cairo_today - 1, cairo_today] LOOP
    SELECT * INTO asg
    FROM public.assignments
    WHERE company_id = p_company_id AND employee_id = p_employee_id AND active_dates @> cand
    LIMIT 1;
    IF NOT FOUND THEN
      CONTINUE;
    END IF;

    SELECT * INTO sh
    FROM public.shift_instances
    WHERE company_id = p_company_id AND employee_id = p_employee_id AND assignment_id = asg.id AND workday = cand;

    IF NOT FOUND THEN
      sched := private.resolve_schedule(p_company_id, p_employee_id, asg.branch_id, cand);
      IF sched.id IS NULL THEN
        INSERT INTO public.shift_instances (
          company_id, assignment_id, employee_id, branch_id, workday, day_kind, flags, rule_snapshot
        ) VALUES (
          p_company_id, asg.id, p_employee_id, asg.branch_id, cand, 'missing_schedule',
          '{"missing_schedule":true}'::jsonb, '{"missing_schedule":true}'::jsonb
        )
        RETURNING * INTO sh;
        PERFORM private.open_review(p_company_id, sh.id, 'missing_schedule', 'missing_schedule:' || sh.id::text);
      ELSE
        SELECT * INTO cls FROM private.classify_day(p_company_id, p_employee_id, asg.branch_id, cand, sched.week_pattern);
        SELECT * INTO win FROM private.apply_shift_window(cand, cls.start_local, cls.end_local);
        INSERT INTO public.shift_instances (
          company_id, assignment_id, employee_id, branch_id, workday, schedule_id,
          starts_at, ends_at, day_kind, flags, rule_snapshot
        ) VALUES (
          p_company_id, asg.id, p_employee_id, asg.branch_id, cand, sched.id,
          win.start_at, win.end_at, cls.day_kind, '{}'::jsonb, cls.snapshot
        )
        RETURNING * INTO sh;
      END IF;
    ELSE
      sh := private.reclassify_open_shift(p_company_id, sh.id);
    END IF;

    IF cand = cairo_today - 1 THEN
      IF sh.starts_at IS NOT NULL AND sh.ends_at IS NOT NULL AND sh.starts_at <= p_at AND p_at < sh.ends_at THEN
        RETURN sh;
      END IF;
      IF private.open_interval_eligible(p_company_id, p_employee_id, p_at)
         AND EXISTS (
           SELECT 1 FROM public.intervals i
           WHERE i.company_id = p_company_id AND i.shift_id = sh.id AND i.state = 'open'
         ) THEN
        RETURN sh;
      END IF;
    ELSE
      chosen := sh;
    END IF;
  END LOOP;

  IF chosen.id IS NULL THEN
    RAISE EXCEPTION 'no_assignment' USING ERRCODE = 'P0001';
  END IF;
  RETURN chosen;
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
BEGIN
  SELECT * INTO sh FROM public.shift_instances WHERE company_id = p_company_id AND id = p_shift_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;
  IF private.period_is_closed(p_company_id, sh.branch_id, sh.workday) THEN
    RETURN;
  END IF;

  sh := private.reclassify_open_shift(p_company_id, p_shift_id);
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

CREATE OR REPLACE FUNCTION private.day_is_due(p_shift public.shift_instances, p_day date)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
BEGIN
  IF p_shift.ends_at IS NOT NULL THEN
    RETURN p_shift.ends_at <= now();
  END IF;
  RETURN p_day < private.cairo_date(now());
END;
$$;

CREATE OR REPLACE FUNCTION private.materialize_due_day(
  p_company_id uuid,
  p_employee_id uuid,
  p_day date
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  asg public.assignments%ROWTYPE;
  sh public.shift_instances%ROWTYPE;
  sched public.schedule_versions%ROWTYPE;
  has_punch boolean;
BEGIN
  SELECT * INTO asg
  FROM public.assignments
  WHERE company_id = p_company_id AND employee_id = p_employee_id AND active_dates @> p_day
  LIMIT 1;
  IF NOT FOUND THEN
    RETURN;
  END IF;
  IF private.period_is_closed(p_company_id, asg.branch_id, p_day) THEN
    RETURN;
  END IF;
  sched := private.resolve_schedule(p_company_id, p_employee_id, asg.branch_id, p_day);
  SELECT EXISTS (
    SELECT 1 FROM public.punches p
    WHERE p.company_id = p_company_id
      AND p.employee_id = p_employee_id
      AND private.cairo_date(p.occurred_at) IN (p_day, p_day + 1)
  ) INTO has_punch;
  IF sched.id IS NULL AND NOT has_punch THEN
    RETURN;
  END IF;
  sh := private.ensure_shift(p_company_id, p_employee_id, private.cairo_ts(p_day, time '12:00'));
  IF sh.workday IS DISTINCT FROM p_day THEN
    SELECT * INTO sh
    FROM public.shift_instances
    WHERE company_id = p_company_id AND employee_id = p_employee_id AND workday = p_day;
  END IF;
  IF sh.id IS NULL THEN
    RETURN;
  END IF;
  sh := private.reclassify_open_shift(p_company_id, sh.id);
  IF private.day_is_due(sh, p_day) THEN
    PERFORM private.rebuild_shift(p_company_id, sh.id);
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION private.recover_due_work(p_company_id uuid DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  sh public.shift_instances%ROWTYPE;
  sess public.sessions%ROWTYPE;
  asg public.assignments%ROWTYPE;
  today date := private.cairo_date(now());
  d date;
  last_day date;
BEGIN
  PERFORM private.apply_due_transfers(p_company_id);

  UPDATE public.sessions
  SET state = 'expired', updated_at = now()
  WHERE state = 'active'
    AND upper(validity) IS NOT NULL
    AND upper(validity) <= now()
    AND (p_company_id IS NULL OR company_id = p_company_id);

  FOR sess IN
    SELECT * FROM public.sessions
    WHERE state = 'active'
      AND upper(validity) IS NOT NULL
      AND upper(validity) > now()
      AND upper(validity) <= now() + interval '15 minutes'
      AND (p_company_id IS NULL OR company_id = p_company_id)
  LOOP
    PERFORM private.raise_alert(sess.company_id, sess.branch_id, 'session_ending', 'session_end:' || sess.branch_id::text);
  END LOOP;

  FOR asg IN
    SELECT * FROM public.assignments
    WHERE (p_company_id IS NULL OR company_id = p_company_id)
      AND active_dates && daterange(today - 62, today + 1, '[)')
  LOOP
    d := greatest(coalesce(lower(asg.active_dates), today - 62), today - 62);
    last_day := least(today, coalesce(upper(asg.active_dates) - 1, today));
    WHILE d <= last_day LOOP
      IF NOT EXISTS (
        SELECT 1
        FROM public.operational_days od
        JOIN public.shift_instances s ON s.company_id = od.company_id AND s.id = od.shift_id
        WHERE od.company_id = asg.company_id
          AND od.employee_id = asg.employee_id
          AND od.workday = d
      ) OR d >= today - 1 THEN
        PERFORM private.materialize_due_day(asg.company_id, asg.employee_id, d);
      END IF;
      d := d + 1;
    END LOOP;
  END LOOP;

  FOR sh IN
    SELECT s.* FROM public.shift_instances s
    WHERE (p_company_id IS NULL OR s.company_id = p_company_id)
      AND NOT private.period_is_closed(s.company_id, s.branch_id, s.workday)
      AND (
        (s.ends_at IS NOT NULL AND s.ends_at <= now())
        OR (s.ends_at IS NULL AND s.workday < today)
      )
      AND (
        NOT EXISTS (
          SELECT 1 FROM public.operational_days od
          WHERE od.company_id = s.company_id AND od.shift_id = s.id
        )
        OR EXISTS (
          SELECT 1 FROM public.intervals i
          WHERE i.company_id = s.company_id AND i.shift_id = s.id AND i.state = 'open'
        )
      )
  LOOP
    IF EXISTS (
      SELECT 1 FROM public.intervals i
      WHERE i.company_id = sh.company_id AND i.shift_id = sh.id AND i.state = 'open'
    ) THEN
      PERFORM private.raise_alert(sh.company_id, sh.branch_id, 'missing_out', 'shift_end:' || sh.id::text);
    END IF;
    PERFORM private.rebuild_shift(sh.company_id, sh.id);
  END LOOP;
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

  FOR existing IN
    SELECT * FROM public.schedule_versions
    WHERE company_id = p_company_id
      AND branch_id IS NOT DISTINCT FROM (p_payload->>'branch_id')::uuid
      AND employee_id IS NOT DISTINCT FROM emp
      AND active_dates && daterange(start_on, end_on, '[)')
    ORDER BY lower(active_dates)
  LOOP
    IF lower(existing.active_dates) >= start_on THEN
      RAISE EXCEPTION 'schedule_conflict' USING ERRCODE = 'P0001';
    END IF;
    IF upper(existing.active_dates) IS NULL OR upper(existing.active_dates) > start_on THEN
      UPDATE public.schedule_versions
      SET active_dates = daterange(lower(existing.active_dates), start_on, '[)')
      WHERE company_id = p_company_id AND id = existing.id;
    END IF;
  END LOOP;

  SELECT min(lower(sv.active_dates)) INTO next_start
  FROM public.schedule_versions sv
  WHERE sv.company_id = p_company_id
    AND sv.branch_id IS NOT DISTINCT FROM (p_payload->>'branch_id')::uuid
    AND sv.employee_id IS NOT DISTINCT FROM emp
    AND lower(sv.active_dates) > start_on;
  IF end_on IS NULL AND next_start IS NOT NULL THEN
    end_on := next_start;
  END IF;

  IF lock_branch IS NULL THEN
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
      d := start_on;
      WHILE d < coalesce(end_on, start_on + 1) LOOP
        PERFORM private.bump_period(p_company_id, rec.id, d);
        d := (date_trunc('month', d) + interval '1 month')::date;
      END LOOP;
    END LOOP;
  ELSE
    d := start_on;
    WHILE d < coalesce(end_on, start_on + 1) LOOP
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

CREATE OR REPLACE FUNCTION private.exception_conflicts_mission(
  p_company_id uuid,
  p_employee_id uuid,
  p_branch_id uuid,
  p_workday date
)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.exceptions e
    WHERE e.company_id = p_company_id
      AND e.workday = p_workday
      AND e.kind IN ('holiday', 'rest')
      AND (
        (e.employee_id IS NOT DISTINCT FROM p_employee_id AND e.branch_id IS NOT DISTINCT FROM p_branch_id)
        OR (p_employee_id IS NOT NULL AND e.employee_id IS NULL AND e.branch_id IS NULL)
        OR (p_employee_id IS NOT NULL AND e.employee_id IS NULL AND e.branch_id = p_branch_id)
      )
  );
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
  rec record;
  sh public.shift_instances%ROWTYPE;
BEGIN
  IF v_from IS NULL OR v_to IS NULL OR v_to < v_from THEN
    RAISE EXCEPTION 'invalid_range' USING ERRCODE = 'P0001';
  END IF;
  IF v_branch IS NULL AND v_employee IS NOT NULL THEN
    SELECT a.branch_id INTO v_branch FROM public.assignments a
    WHERE a.company_id = p_company_id AND a.employee_id = v_employee AND a.active_dates @> v_from
    LIMIT 1;
  END IF;

  v_workday := v_from;
  WHILE v_workday <= v_to LOOP
    IF p_payload->>'kind' = 'mission'
       AND private.exception_conflicts_mission(p_company_id, v_employee, v_branch, v_workday)
       AND coalesce((p_payload->>'resolve_conflict')::boolean, false) IS NOT TRUE THEN
      RAISE EXCEPTION 'mission_conflict' USING ERRCODE = 'P0001';
    END IF;
    v_workday := v_workday + 1;
  END LOOP;

  v_workday := v_from;
  WHILE v_workday <= v_to LOOP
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
    first_id := coalesce(first_id, new_id);
    IF v_branch IS NULL THEN
      FOR rec IN SELECT b.id FROM public.branches b WHERE b.company_id = p_company_id AND b.archived_at IS NULL LOOP
        PERFORM private.bump_period(p_company_id, rec.id, v_workday);
      END LOOP;
    ELSE
      PERFORM private.bump_period(p_company_id, v_branch, v_workday);
    END IF;
    FOR sh IN
      SELECT * FROM public.shift_instances
      WHERE company_id = p_company_id
        AND workday = v_workday
        AND (v_employee IS NULL OR employee_id = v_employee)
        AND (v_branch IS NULL OR branch_id = v_branch)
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
      IF sched.id IS NOT NULL THEN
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

CREATE OR REPLACE FUNCTION public.manual_punch(
  p_company_id uuid,
  p_employee_id uuid,
  p_action text,
  p_occurred_at timestamptz,
  p_reason text,
  p_shift_id uuid DEFAULT NULL,
  p_review_id uuid DEFAULT NULL,
  p_request_id uuid DEFAULT NULL,
  p_expected_version integer DEFAULT NULL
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
  existing private.manual_punch_requests%ROWTYPE;
  day_version integer;
  rv public.reviews%ROWTYPE;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  IF p_request_id IS NOT NULL THEN
    SELECT * INTO existing FROM private.manual_punch_requests WHERE request_id = p_request_id;
    IF FOUND THEN
      IF existing.company_id IS DISTINCT FROM p_company_id
         OR existing.review_id IS DISTINCT FROM p_review_id
         OR existing.employee_id IS DISTINCT FROM p_employee_id
         OR existing.shift_id IS DISTINCT FROM p_shift_id
         OR existing.action IS DISTINCT FROM p_action
         OR existing.occurred_at IS DISTINCT FROM p_occurred_at
         OR existing.expected_version IS DISTINCT FROM p_expected_version
         OR existing.reason IS DISTINCT FROM p_reason THEN
        RAISE EXCEPTION 'request_conflict' USING ERRCODE = 'P0001';
      END IF;
      RETURN jsonb_build_object('punch_id', existing.punch_id, 'replay', true, 'shift_id', existing.shift_id);
    END IF;
  END IF;
  IF p_shift_id IS NOT NULL THEN
    SELECT * INTO sh
    FROM public.shift_instances
    WHERE company_id = p_company_id AND id = p_shift_id AND employee_id = p_employee_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'shift_not_found' USING ERRCODE = 'P0001';
    END IF;
  ELSE
    sh := private.ensure_shift(p_company_id, p_employee_id, p_occurred_at);
  END IF;
  IF p_review_id IS NOT NULL THEN
    SELECT * INTO rv FROM public.reviews
    WHERE company_id = p_company_id AND id = p_review_id AND shift_id = sh.id;
    IF NOT FOUND OR rv.status <> 'open' THEN
      RAISE EXCEPTION 'version_conflict' USING ERRCODE = 'P0001';
    END IF;
    IF rv.kind = 'missing_schedule' THEN
      RAISE EXCEPTION 'missing_schedule' USING ERRCODE = 'P0001';
    END IF;
  END IF;
  SELECT od.source_version INTO day_version
  FROM public.operational_days od
  WHERE od.company_id = p_company_id AND od.shift_id = sh.id;
  IF p_expected_version IS NOT NULL AND coalesce(day_version, 1) IS DISTINCT FROM p_expected_version THEN
    RAISE EXCEPTION 'version_conflict' USING ERRCODE = 'P0001';
  END IF;
  IF p_review_id IS NOT NULL
     AND rv.kind = 'missing_out'
     AND p_action = 'OUT'
     AND EXISTS (
       SELECT 1
       FROM public.intervals i
       WHERE i.company_id = p_company_id
         AND i.shift_id = sh.id
         AND i.exit_id IS NOT NULL
         AND (
           rv.source_key IS NULL
           OR i.entry_id::text = split_part(rv.source_key, ':', 2)
         )
     ) THEN
    RAISE EXCEPTION 'version_conflict' USING ERRCODE = 'P0001';
  END IF;
  IF p_review_id IS NOT NULL
     AND rv.kind = 'missing_in'
     AND p_action = 'IN'
     AND EXISTS (
       SELECT 1
       FROM public.intervals i
       WHERE i.company_id = p_company_id
         AND i.shift_id = sh.id
         AND i.entry_id IS NOT NULL
         AND (
           rv.source_key IS NULL
           OR i.exit_id::text = split_part(rv.source_key, ':', 2)
         )
     ) THEN
    RAISE EXCEPTION 'version_conflict' USING ERRCODE = 'P0001';
  END IF;
  PERFORM private.assert_shift_correction(sh, p_occurred_at);
  PERFORM private.lock_branch_month(p_company_id, sh.branch_id, sh.workday, NULL);
  PERFORM private.bump_period(p_company_id, sh.branch_id, sh.workday);
  INSERT INTO public.punches (
    company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
  ) VALUES (
    p_company_id, p_employee_id, sh.branch_id, sh.assignment_id, sh.id, p_action, p_occurred_at, 'manual', uid, p_reason
  ) RETURNING id INTO pid;
  IF p_request_id IS NOT NULL THEN
    INSERT INTO private.manual_punch_requests (
      request_id, company_id, review_id, punch_id, employee_id, shift_id, action, occurred_at, expected_version, reason
    ) VALUES (
      p_request_id, p_company_id, p_review_id, pid, p_employee_id, sh.id, p_action, p_occurred_at, p_expected_version, p_reason
    );
  END IF;
  PERFORM private.rebuild_shift(p_company_id, sh.id);
  PERFORM private.append_audit(p_company_id, uid, 'punch', pid::text, 'manual', p_reason, NULL,
    jsonb_build_object('action', p_action, 'occurred_at', p_occurred_at, 'shift_id', sh.id));
  RETURN jsonb_build_object('punch_id', pid, 'shift_id', sh.id, 'workday', sh.workday);
END;
$$;

CREATE OR REPLACE FUNCTION private.effective_report_punches(p_company_id uuid)
RETURNS TABLE (
  punch_id uuid,
  employee_id uuid,
  branch_id uuid,
  assignment_id uuid,
  shift_id uuid,
  action text,
  occurred_at timestamptz,
  source text,
  workday date
)
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT p.id,
         p.employee_id,
         p.branch_id,
         p.assignment_id,
         coalesce(r.shift_id, p.shift_id),
         coalesce(r.effective_action, p.action),
         coalesce(r.occurred_at, p.occurred_at),
         p.source,
         s.workday
  FROM public.punches p
  LEFT JOIN LATERAL (
    SELECT pr.effective_action, pr.occurred_at, pr.voided, pr.shift_id
    FROM public.punch_revisions pr
    WHERE pr.company_id = p.company_id AND pr.punch_id = p.id
    ORDER BY pr.revision DESC
    LIMIT 1
  ) r ON true
  LEFT JOIN public.shift_instances s
    ON s.company_id = p.company_id AND s.id = coalesce(r.shift_id, p.shift_id)
  WHERE p.company_id = p_company_id
    AND coalesce(r.voided, false) = false;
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
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (SELECT 1 FROM public.report_runs WHERE company_id = p_company_id AND request_id = p_request_id AND status = 'success') THEN
    RETURN public.read_last_report(p_company_id, kind, coalesce(p_filters, '{}'::jsonb) - 'kind');
  END IF;

  SELECT coalesce(jsonb_object_agg(bp.branch_id::text || ':' || bp.month_start::text, bp.source_version), '{}'::jsonb)
    INTO versions
  FROM public.branch_periods bp
  WHERE bp.company_id = p_company_id
    AND (p_filters->>'branch_id' IS NULL OR bp.branch_id = (p_filters->>'branch_id')::uuid);

  BEGIN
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
               coalesce(sum(od.after_shift), 0) AS after_shift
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
          'shortfall', rec.shortfall, 'after_shift', rec.after_shift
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
          'after_shift', rec.after_shift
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

CREATE OR REPLACE FUNCTION private.report_is_stale(p_run public.report_runs)
RETURNS boolean
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  current_versions jsonb;
BEGIN
  SELECT coalesce(jsonb_object_agg(bp.branch_id::text || ':' || bp.month_start::text, bp.source_version), '{}'::jsonb)
    INTO current_versions
  FROM public.branch_periods bp
  WHERE bp.company_id = p_run.company_id
    AND (p_run.filters->>'branch_id' IS NULL OR bp.branch_id = (p_run.filters->>'branch_id')::uuid);
  RETURN p_run.source_versions IS DISTINCT FROM current_versions;
END;
$$;

CREATE OR REPLACE FUNCTION public.read_last_report(
  p_company_id uuid,
  p_report_type text,
  p_filters jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  run public.report_runs%ROWTYPE;
BEGIN
  SELECT * INTO run
  FROM public.report_runs
  WHERE company_id = p_company_id
    AND filter_key = private.filter_key(p_report_type, p_filters)
    AND status = 'success'
  ORDER BY calculated_at DESC
  LIMIT 1;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('found', false);
  END IF;
  RETURN jsonb_build_object(
    'found', true,
    'run_id', run.id,
    'calculated_at', run.calculated_at,
    'row_count', run.row_count,
    'stale', private.report_is_stale(run),
    'source_versions', run.source_versions,
    'filters', run.filters,
    'report_type', run.report_type
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.read_report_run(
  p_company_id uuid,
  p_run_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  run public.report_runs%ROWTYPE;
BEGIN
  SELECT * INTO run
  FROM public.report_runs
  WHERE company_id = p_company_id AND id = p_run_id AND status = 'success';
  IF NOT FOUND THEN
    RETURN jsonb_build_object('found', false);
  END IF;
  RETURN jsonb_build_object(
    'found', true,
    'run_id', run.id,
    'calculated_at', run.calculated_at,
    'row_count', run.row_count,
    'stale', private.report_is_stale(run),
    'filters', run.filters,
    'report_type', run.report_type
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.read_dashboard(p_company_id uuid, p_branch_id uuid DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  open_alerts integer;
  present integer;
  absent integer;
  incomplete integer;
  reviews integer;
  today date := private.cairo_date(now());
  company_name text;
  scope_label text;
  recent jsonb;
BEGIN
  PERFORM private.recover_due_work(p_company_id);
  SELECT name INTO company_name FROM public.companies WHERE id = p_company_id;
  IF p_branch_id IS NULL THEN
    scope_label := company_name;
  ELSE
    SELECT name INTO scope_label FROM public.branches WHERE company_id = p_company_id AND id = p_branch_id;
  END IF;
  SELECT count(*) INTO open_alerts
  FROM public.alerts
  WHERE company_id = p_company_id AND resolved_at IS NULL
    AND (p_branch_id IS NULL OR branch_id = p_branch_id);
  SELECT count(*) INTO present
  FROM public.intervals i
  JOIN public.shift_instances s ON s.company_id = i.company_id AND s.id = i.shift_id
  WHERE i.company_id = p_company_id AND i.state = 'open'
    AND (p_branch_id IS NULL OR s.branch_id = p_branch_id);
  SELECT count(*) INTO absent
  FROM public.operational_days
  WHERE company_id = p_company_id AND workday = today AND status = 'absent'
    AND (p_branch_id IS NULL OR branch_id = p_branch_id);
  SELECT count(*) INTO incomplete
  FROM public.intervals i
  JOIN public.shift_instances s ON s.company_id = i.company_id AND s.id = i.shift_id
  WHERE i.company_id = p_company_id AND i.state IN ('missing_in', 'missing_out')
    AND (p_branch_id IS NULL OR s.branch_id = p_branch_id);
  SELECT count(*) INTO reviews
  FROM public.reviews r
  JOIN public.shift_instances s ON s.company_id = r.company_id AND s.id = r.shift_id
  WHERE r.company_id = p_company_id AND r.status = 'open'
    AND (p_branch_id IS NULL OR s.branch_id = p_branch_id);
  SELECT coalesce(jsonb_agg(item), '[]'::jsonb) INTO recent
  FROM (
    SELECT jsonb_build_object(
      'employee_name', e.name,
      'action', ep.action,
      'occurred_at', ep.occurred_at
    ) AS item
    FROM private.effective_report_punches(p_company_id) ep
    JOIN public.employees e ON e.company_id = p_company_id AND e.id = ep.employee_id
    WHERE (p_branch_id IS NULL OR ep.branch_id = p_branch_id)
    ORDER BY ep.occurred_at DESC, ep.punch_id DESC
    LIMIT 8
  ) q;
  RETURN jsonb_build_object(
    'company_id', p_company_id,
    'company_name', company_name,
    'scope_label', scope_label,
    'open_alerts', open_alerts,
    'present', present,
    'absent', absent,
    'incomplete', incomplete,
    'review_count', reviews,
    'recent', recent,
    'generated_at', now(),
    'workday', today
  );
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
GRANT EXECUTE ON FUNCTION public.check_close(uuid, uuid, date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.close_month(uuid, uuid, date, bigint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.manual_punch(uuid, uuid, text, timestamptz, text, uuid, uuid, uuid, integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.refresh_report(uuid, text, jsonb, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.read_last_report(uuid, text, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.read_report_run(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.read_dashboard(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.export_csv(uuid, uuid, jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.export_csv(uuid, uuid, jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.read_report_run(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.period_is_closed(uuid, uuid, date) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.apply_shift_window(date, time, time) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.reclassify_open_shift(uuid, uuid) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.day_is_due(public.shift_instances, date) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.exception_conflicts_mission(uuid, uuid, uuid, date) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.effective_report_punches(uuid) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.report_is_stale(public.report_runs) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.recover_due_work(uuid) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.materialize_due_day(uuid, uuid, date) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.rebuild_shift(uuid, uuid) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.ensure_shift(uuid, uuid, timestamptz) TO postgres, service_role;

