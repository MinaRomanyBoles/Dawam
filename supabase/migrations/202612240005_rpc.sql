-- Helpers, time calculation, atomic punch, manager RPCs, reports, and month close.

CREATE OR REPLACE FUNCTION private.haversine_m(
  lat1 double precision,
  lng1 double precision,
  lat2 double precision,
  lng2 double precision
)
RETURNS double precision
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT 6371000 * 2 * atan2(
    sqrt(
      sin(radians(lat2 - lat1) / 2) ^ 2
      + cos(radians(lat1)) * cos(radians(lat2)) * sin(radians(lng2 - lng1) / 2) ^ 2
    ),
    sqrt(
      1 - (
        sin(radians(lat2 - lat1) / 2) ^ 2
        + cos(radians(lat1)) * cos(radians(lat2)) * sin(radians(lng2 - lng1) / 2) ^ 2
      )
    )
  );
$$;

CREATE OR REPLACE FUNCTION private.cairo_date(p_at timestamptz)
RETURNS date
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT (p_at AT TIME ZONE 'Africa/Cairo')::date;
$$;

CREATE OR REPLACE FUNCTION private.cairo_ts(p_day date, p_time time)
RETURNS timestamptz
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT (p_day + p_time) AT TIME ZONE 'Africa/Cairo';
$$;

CREATE OR REPLACE FUNCTION private.us_between(p_start timestamptz, p_end timestamptz)
RETURNS bigint
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT CASE
    WHEN p_start IS NULL OR p_end IS NULL OR p_end <= p_start THEN 0
    ELSE round(EXTRACT(EPOCH FROM (p_end - p_start)) * 1000000)::bigint
  END;
$$;

CREATE OR REPLACE FUNCTION private.token_digest(p_secret text)
RETURNS text
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT encode(extensions.digest(convert_to(p_secret, 'UTF8'), 'sha256'), 'hex');
$$;

CREATE OR REPLACE FUNCTION private.hash_pin(p_pin text)
RETURNS text
LANGUAGE sql
VOLATILE
SET search_path = ''
AS $$
  SELECT extensions.crypt(p_pin, extensions.gen_salt('bf'));
$$;

CREATE OR REPLACE FUNCTION private.random_pin()
RETURNS text
LANGUAGE plpgsql
VOLATILE
SET search_path = ''
AS $$
DECLARE
  n integer;
BEGIN
  n := (get_byte(extensions.gen_random_bytes(3), 0)::int << 16)
     + (get_byte(extensions.gen_random_bytes(3), 1)::int << 8)
     + get_byte(extensions.gen_random_bytes(3), 2)::int;
  RETURN lpad((n % 1000000)::text, 6, '0');
END;
$$;

CREATE OR REPLACE FUNCTION private.random_employee_code()
RETURNS text
LANGUAGE plpgsql
VOLATILE
SET search_path = ''
AS $$
DECLARE
  candidate text;
BEGIN
  LOOP
    candidate := lpad((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint % 100000000)::text, 8, '0');
    EXIT WHEN NOT EXISTS (SELECT 1 FROM public.employees e WHERE e.employee_code = candidate);
  END LOOP;
  RETURN candidate;
END;
$$;

CREATE OR REPLACE FUNCTION private.csv_cell(p_value text)
RETURNS text
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v text := coalesce(p_value, '');
BEGIN
  IF v ~ '^[=+\-@\t\r]' THEN
    v := '''' || v;
  END IF;
  IF v ~ '[,"\n\r]' THEN
    v := '"' || replace(v, '"', '""') || '"';
  END IF;
  RETURN v;
END;
$$;

CREATE OR REPLACE FUNCTION private.append_audit(
  p_company_id uuid,
  p_actor uuid,
  p_entity_type text,
  p_entity_key text,
  p_action text,
  p_reason text,
  p_old jsonb,
  p_new jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.audit_events (
    company_id, actor_id, entity_type, entity_key, action, reason, old_values, new_values
  ) VALUES (
    p_company_id, p_actor, p_entity_type, p_entity_key, p_action, p_reason,
    p_old, p_new
  );
END;
$$;

CREATE OR REPLACE FUNCTION private.require_owner(p_company_id uuid)
RETURNS uuid
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  RETURN uid;
END;
$$;

CREATE OR REPLACE FUNCTION private.ensure_period(p_company_id uuid, p_branch_id uuid, p_workday date)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  m date := date_trunc('month', p_workday)::date;
BEGIN
  INSERT INTO public.branch_periods (company_id, branch_id, month_start)
  VALUES (p_company_id, p_branch_id, m)
  ON CONFLICT (company_id, branch_id, month_start) DO NOTHING;
END;
$$;

CREATE OR REPLACE FUNCTION private.bump_period(p_company_id uuid, p_branch_id uuid, p_workday date)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  m date := date_trunc('month', p_workday)::date;
  st text;
BEGIN
  PERFORM private.ensure_period(p_company_id, p_branch_id, p_workday);
  SELECT state INTO st
  FROM public.branch_periods
  WHERE company_id = p_company_id AND branch_id = p_branch_id AND month_start = m
  FOR UPDATE;
  IF st = 'closed' THEN
    RAISE EXCEPTION 'period_closed' USING ERRCODE = 'P0001';
  END IF;
  UPDATE public.branch_periods
  SET source_version = source_version + 1
  WHERE company_id = p_company_id AND branch_id = p_branch_id AND month_start = m;
END;
$$;

CREATE OR REPLACE FUNCTION private.raise_alert(
  p_company_id uuid,
  p_branch_id uuid,
  p_kind text,
  p_source_key text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.alerts
    WHERE company_id = p_company_id AND source_key = p_source_key AND resolved_at IS NULL
  ) THEN
    RETURN;
  END IF;
  INSERT INTO public.alerts (company_id, branch_id, kind, source_key)
  VALUES (p_company_id, p_branch_id, p_kind, p_source_key);
END;
$$;

CREATE OR REPLACE FUNCTION private.resolve_alert(p_company_id uuid, p_source_key text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  UPDATE public.alerts
  SET resolved_at = now()
  WHERE company_id = p_company_id AND source_key = p_source_key AND resolved_at IS NULL;
END;
$$;

CREATE OR REPLACE FUNCTION private.open_review(
  p_company_id uuid,
  p_shift_id uuid,
  p_kind text,
  p_source_key text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.reviews
    WHERE company_id = p_company_id AND source_key = p_source_key AND status = 'open'
  ) THEN
    RETURN;
  END IF;
  INSERT INTO public.reviews (company_id, shift_id, kind, source_key, status)
  VALUES (p_company_id, p_shift_id, p_kind, p_source_key, 'open');
END;
$$;

-- Merge overlapping/adjacent ranges. Input is an array of tstzrange [).
CREATE OR REPLACE FUNCTION private.merge_ranges(p_ranges tstzrange[])
RETURNS tstzrange[]
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  r tstzrange;
  merged tstzrange[] := ARRAY[]::tstzrange[];
  cur tstzrange;
BEGIN
  IF p_ranges IS NULL THEN
    RETURN merged;
  END IF;
  FOREACH r IN ARRAY p_ranges LOOP
    IF r IS NULL OR isempty(r) THEN
      CONTINUE;
    END IF;
    IF cur IS NULL THEN
      cur := r;
    ELSIF lower(r) <= upper(cur) THEN
      cur := tstzrange(lower(cur), GREATEST(upper(cur), upper(r)), '[)');
    ELSE
      merged := merged || cur;
      cur := r;
    END IF;
  END LOOP;
  IF cur IS NOT NULL THEN
    merged := merged || cur;
  END IF;
  RETURN merged;
END;
$$;

CREATE OR REPLACE FUNCTION private.sort_ranges(p_ranges tstzrange[])
RETURNS tstzrange[]
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT coalesce(array_agg(x ORDER BY lower(x), upper(x)), ARRAY[]::tstzrange[])
  FROM unnest(coalesce(p_ranges, ARRAY[]::tstzrange[])) AS x
  WHERE x IS NOT NULL AND NOT isempty(x);
$$;

CREATE OR REPLACE FUNCTION private.range_len_us(p_range tstzrange)
RETURNS bigint
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT private.us_between(lower(p_range), upper(p_range));
$$;

CREATE OR REPLACE FUNCTION private.intersect_len_us(p_a tstzrange, p_b tstzrange)
RETURNS bigint
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT CASE
    WHEN p_a IS NULL OR p_b IS NULL OR isempty(p_a * p_b) THEN 0
    ELSE private.range_len_us(p_a * p_b)
  END;
$$;

-- Time metrics for complete or partial data. Durations in microseconds.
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

  IF p_day_kind = 'exempt' AND recorded = 0 THEN
    RETURN jsonb_build_object(
      'status', 'exempt', 'partial', false, 'recorded', 0, 'inside', 0,
      'covered', 0, 'before_shift', 0, 'after_shift', 0, 'off_day', 0,
      'late', NULL, 'early', NULL, 'gap', 0, 'shortfall', 0
    );
  END IF;

  IF p_day_kind = 'mission' AND recorded = 0 THEN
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
      status := 'present';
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
    'off_day', CASE WHEN p_day_kind = 'work' THEN 0 ELSE recorded END,
    'late', late,
    'early', early,
    'gap', gap,
    'shortfall', shortfall
  );
END;
$$;

CREATE OR REPLACE FUNCTION private.effective_punches(p_company_id uuid, p_shift_id uuid)
RETURNS TABLE (
  punch_id uuid,
  action text,
  occurred_at timestamptz,
  voided boolean
)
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
  ORDER BY coalesce(r.occurred_at, p.occurred_at), p.id;
$$;

CREATE OR REPLACE FUNCTION private.next_shift_start(p_company_id uuid, p_employee_id uuid, p_after timestamptz)
RETURNS timestamptz
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT min(s.starts_at)
  FROM public.shift_instances s
  WHERE s.company_id = p_company_id
    AND s.employee_id = p_employee_id
    AND s.starts_at IS NOT NULL
    AND s.starts_at > p_after;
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
BEGIN
  SELECT * INTO sh FROM public.shift_instances WHERE company_id = p_company_id AND id = p_shift_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;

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
    INSERT INTO public.intervals (company_id, employee_id, shift_id, entry_id, state, started_at)
    VALUES (p_company_id, sh.employee_id, p_shift_id, open_entry, 'open', open_at);
    complete := false;
    IF sh.ends_at IS NOT NULL AND now() >= sh.ends_at THEN
      PERFORM private.raise_alert(p_company_id, sh.branch_id, 'missing_out', 'shift_end:' || p_shift_id::text);
      PERFORM private.open_review(p_company_id, p_shift_id, 'missing_out', 'missing_out:' || open_entry::text);
    END IF;
  ELSE
    PERFORM private.resolve_alert(p_company_id, 'shift_end:' || p_shift_id::text);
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

CREATE OR REPLACE FUNCTION private.pattern_day(p_pattern jsonb, p_day date)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT p_pattern -> (EXTRACT(ISODOW FROM p_day)::int::text);
$$;

CREATE OR REPLACE FUNCTION private.resolve_schedule(
  p_company_id uuid,
  p_employee_id uuid,
  p_branch_id uuid,
  p_day date
)
RETURNS public.schedule_versions
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  rec public.schedule_versions%ROWTYPE;
BEGIN
  SELECT * INTO rec FROM public.schedule_versions
  WHERE company_id = p_company_id AND employee_id = p_employee_id AND active_dates @> p_day
  LIMIT 1;
  IF FOUND THEN RETURN rec; END IF;
  SELECT * INTO rec FROM public.schedule_versions
  WHERE company_id = p_company_id AND branch_id = p_branch_id AND employee_id IS NULL AND active_dates @> p_day
  LIMIT 1;
  IF FOUND THEN RETURN rec; END IF;
  SELECT * INTO rec FROM public.schedule_versions
  WHERE company_id = p_company_id AND branch_id IS NULL AND employee_id IS NULL AND active_dates @> p_day
  LIMIT 1;
  RETURN rec;
END;
$$;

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
    AND (
      e.employee_id = p_employee_id
      OR (e.employee_id IS NULL AND e.branch_id = p_branch_id)
      OR (e.employee_id IS NULL AND e.branch_id IS NULL)
    )
  ORDER BY
    CASE e.kind
      WHEN 'holiday' THEN 1
      WHEN 'rest' THEN 2
      WHEN 'leave' THEN 3
      WHEN 'exempt' THEN 4
      WHEN 'mission' THEN 5
      WHEN 'shift' THEN 6
      ELSE 9
    END,
    CASE WHEN e.employee_id IS NOT NULL THEN 0 WHEN e.branch_id IS NOT NULL THEN 1 ELSE 2 END
  LIMIT 1;

  IF FOUND AND ex.kind IN ('holiday', 'rest', 'leave', 'exempt', 'mission') THEN
    day_kind := ex.kind;
    start_local := NULL;
    end_local := NULL;
    snapshot := jsonb_build_object('exception_id', ex.id, 'kind', ex.kind, 'reason', ex.reason);
    IF ex.kind = 'mission' AND ex.shift_override IS NOT NULL THEN
      start_local := (ex.shift_override->>'start')::time;
      end_local := (ex.shift_override->>'end')::time;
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

  dayj := private.pattern_day(p_pattern, p_day);
  IF dayj IS NULL OR dayj = 'null'::jsonb THEN
    day_kind := 'rest';
    start_local := NULL;
    end_local := NULL;
    snapshot := jsonb_build_object('source', 'week_pattern', 'rest', true);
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
  start_at timestamptz;
  end_at timestamptz;
  chosen public.shift_instances%ROWTYPE;
BEGIN
  -- Prefer an overnight shift that started yesterday and still covers p_at.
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
        IF cls.start_local IS NOT NULL AND cls.end_local IS NOT NULL THEN
          start_at := private.cairo_ts(cand, cls.start_local);
          IF cls.end_local <= cls.start_local THEN
            end_at := private.cairo_ts(cand + 1, cls.end_local);
          ELSE
            end_at := private.cairo_ts(cand, cls.end_local);
          END IF;
        ELSE
          start_at := NULL;
          end_at := NULL;
        END IF;
        INSERT INTO public.shift_instances (
          company_id, assignment_id, employee_id, branch_id, workday, schedule_id,
          starts_at, ends_at, day_kind, flags, rule_snapshot
        ) VALUES (
          p_company_id, asg.id, p_employee_id, asg.branch_id, cand, sched.id,
          start_at, end_at, cls.day_kind, '{}'::jsonb, cls.snapshot
        )
        RETURNING * INTO sh;
      END IF;
    END IF;

    IF cand = cairo_today - 1 THEN
      IF sh.starts_at IS NOT NULL AND sh.ends_at IS NOT NULL AND sh.starts_at <= p_at AND p_at < sh.ends_at THEN
        RETURN sh;
      END IF;
      IF EXISTS (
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

CREATE OR REPLACE FUNCTION private.current_session(p_company_id uuid, p_branch_id uuid, p_at timestamptz)
RETURNS public.sessions
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  s public.sessions%ROWTYPE;
BEGIN
  SELECT * INTO s
  FROM public.sessions
  WHERE company_id = p_company_id AND branch_id = p_branch_id
  ORDER BY lower(validity) DESC
  LIMIT 1;
  RETURN s;
END;
$$;

CREATE OR REPLACE FUNCTION private.latest_policy(p_company_id uuid, p_session_id uuid)
RETURNS public.policy_versions
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT *
  FROM public.policy_versions
  WHERE company_id = p_company_id AND session_id = p_session_id
  ORDER BY revision DESC
  LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION private.last_success_at(p_company_id uuid, p_employee_id uuid)
RETURNS timestamptz
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT max(p.occurred_at)
  FROM public.punches p
  WHERE p.company_id = p_company_id AND p.employee_id = p_employee_id;
$$;

CREATE OR REPLACE FUNCTION private.open_interval_for(p_company_id uuid, p_employee_id uuid)
RETURNS public.intervals
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT * FROM public.intervals
  WHERE company_id = p_company_id AND employee_id = p_employee_id AND state = 'open'
  LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION private.rate_locked(p_key text)
RETURNS integer
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  until_at timestamptz;
BEGIN
  SELECT locked_until INTO until_at FROM private.punch_rate_limits WHERE identity_key = p_key;
  IF until_at IS NOT NULL AND until_at > now() THEN
    RETURN GREATEST(1, ceil(EXTRACT(EPOCH FROM (until_at - now())))::int);
  END IF;
  RETURN 0;
END;
$$;

CREATE OR REPLACE FUNCTION private.rate_fail(p_key text)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  cnt integer;
  wait_s integer;
BEGIN
  INSERT INTO private.punch_rate_limits (identity_key, fail_count, last_fail_at, updated_at)
  VALUES (p_key, 1, now(), now())
  ON CONFLICT (identity_key) DO UPDATE
    SET fail_count = private.punch_rate_limits.fail_count + 1,
        last_fail_at = now(),
        updated_at = now()
  RETURNING fail_count INTO cnt;

  wait_s := CASE
    WHEN cnt = 1 THEN 1
    WHEN cnt = 2 THEN 2
    WHEN cnt = 3 THEN 4
    WHEN cnt = 4 THEN 8
    ELSE 60
  END;

  UPDATE private.punch_rate_limits
  SET locked_until = now() + make_interval(secs => wait_s)
  WHERE identity_key = p_key;
  RETURN wait_s;
END;
$$;

CREATE OR REPLACE FUNCTION private.rate_clear(p_key text)
RETURNS void
LANGUAGE sql
SECURITY DEFINER
SET search_path = ''
AS $$
  DELETE FROM private.punch_rate_limits WHERE identity_key = p_key;
$$;

CREATE OR REPLACE FUNCTION private.generic_fail(p_retry integer DEFAULT 0)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'ok', false,
    'error', 'verification_failed',
    'retry_after_s', p_retry
  );
$$;

-- Employee prepare / record. Granted to service_role only.
CREATE OR REPLACE FUNCTION public.employee_prepare_punch(
  p_request_id uuid,
  p_employee_code text,
  p_pin text,
  p_action text,
  p_branch_token text DEFAULT NULL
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
  asg public.assignments%ROWTYPE;
  sh public.shift_instances%ROWTYPE;
  sess public.sessions%ROWTYPE;
  pol public.policy_versions%ROWTYPE;
  existing public.punch_attempts%ROWTYPE;
  punch public.punches%ROWTYPE;
  digest text;
  challenge text;
  last_ok timestamptz;
  open_i public.intervals%ROWTYPE;
  in_service boolean;
  session_live boolean;
  session_stopped boolean;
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
  IF FOUND THEN
    IF existing.employee_id IS DISTINCT FROM emp.id OR existing.action IS DISTINCT FROM p_action THEN
      RETURN jsonb_build_object('ok', false, 'error', 'request_conflict');
    END IF;
    IF existing.result = 'accepted' THEN
      SELECT * INTO punch FROM public.punches WHERE company_id = emp.company_id AND attempt_id = existing.id;
      RETURN jsonb_build_object(
        'ok', true, 'replay', true, 'accepted', true,
        'request_id', p_request_id, 'punch_id', punch.id,
        'action', punch.action, 'occurred_at', punch.occurred_at
      );
    END IF;
    RETURN jsonb_build_object('ok', false, 'error', 'request_final', 'reason', existing.reason_code);
  END IF;

  BEGIN
    sh := private.ensure_shift(emp.company_id, emp.id, now());
  EXCEPTION WHEN OTHERS THEN
    sh := NULL;
  END;

  SELECT * INTO asg FROM public.assignments
  WHERE company_id = emp.company_id AND employee_id = emp.id AND active_dates @> private.cairo_date(now())
  LIMIT 1;
  in_service := FOUND AND emp.archived_at IS NULL;

  IF sh.id IS NOT NULL THEN
    sess := private.current_session(emp.company_id, sh.branch_id, now());
  ELSIF asg.id IS NOT NULL THEN
    sess := private.current_session(emp.company_id, asg.branch_id, now());
  END IF;

  session_stopped := sess.id IS NOT NULL AND sess.state = 'stopped';
  session_live := sess.id IS NOT NULL AND sess.state = 'active' AND sess.validity @> now();

  IF sess.id IS NOT NULL THEN
    pol := private.latest_policy(emp.company_id, sess.id);
  END IF;

  IF pol.requires_qr THEN
    IF p_branch_token IS NULL THEN
      RETURN jsonb_build_object('ok', false, 'error', 'qr_required');
    END IF;
    digest := private.token_digest(p_branch_token);
    IF NOT EXISTS (
      SELECT 1 FROM public.branch_tokens t
      WHERE t.company_id = emp.company_id
        AND t.branch_id = coalesce(sh.branch_id, asg.branch_id)
        AND t.token_digest = digest
        AND t.revoked_at IS NULL
    ) THEN
      RETURN jsonb_build_object('ok', false, 'error', 'qr_mismatch');
    END IF;
  END IF;

  last_ok := private.last_success_at(emp.company_id, emp.id);
  IF last_ok IS NOT NULL AND now() < last_ok + interval '5 minutes' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'cooldown', 'retry_after_s',
      ceil(EXTRACT(EPOCH FROM ((last_ok + interval '5 minutes') - now())))::int);
  END IF;

  open_i := private.open_interval_for(emp.company_id, emp.id);

  IF session_stopped THEN
    RETURN jsonb_build_object('ok', false, 'error', 'session_stopped');
  END IF;

  IF p_action = 'IN' AND (NOT in_service OR NOT session_live) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'in_not_allowed');
  END IF;

  IF p_action = 'OUT' AND NOT session_live THEN
    IF open_i.id IS NULL THEN
      RETURN jsonb_build_object('ok', false, 'error', 'out_not_allowed');
    END IF;
  END IF;

  challenge := encode(extensions.gen_random_bytes(24), 'hex');
  INSERT INTO private.punch_challenges (
    request_id, company_id, employee_id, branch_id, action, credential_version,
    policy_id, challenge_digest, expires_at
  ) VALUES (
    p_request_id, emp.company_id, emp.id, coalesce(sh.branch_id, asg.branch_id), p_action,
    secret.credential_version, pol.id, private.token_digest(challenge), now() + interval '2 minutes'
  )
  ON CONFLICT (request_id) WHERE consumed_at IS NULL DO UPDATE
    SET challenge_digest = EXCLUDED.challenge_digest,
        expires_at = EXCLUDED.expires_at,
        credential_version = EXCLUDED.credential_version;

  RETURN jsonb_build_object(
    'ok', true,
    'challenge', challenge,
    'requires_qr', coalesce(pol.requires_qr, false),
    'requires_location', coalesce(pol.requires_location, false),
    'action', p_action,
    'request_id', p_request_id
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.employee_record_punch(
  p_request_id uuid,
  p_challenge text,
  p_branch_token text DEFAULT NULL,
  p_lat double precision DEFAULT NULL,
  p_lng double precision DEFAULT NULL,
  p_accuracy_m double precision DEFAULT NULL,
  p_measured_at timestamptz DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  ch private.punch_challenges%ROWTYPE;
  emp public.employees%ROWTYPE;
  secret public.employee_secrets%ROWTYPE;
  sh public.shift_instances%ROWTYPE;
  asg public.assignments%ROWTYPE;
  sess public.sessions%ROWTYPE;
  pol public.policy_versions%ROWTYPE;
  existing public.punch_attempts%ROWTYPE;
  punch public.punches%ROWTYPE;
  attempt_id uuid;
  punch_id uuid;
  last_ok timestamptz;
  dist double precision;
  age_s double precision;
  verdict text;
  reason text;
  open_i public.intervals%ROWTYPE;
  session_live boolean;
  session_stopped boolean;
  in_service boolean;
  occurred timestamptz := now();
BEGIN
  IF p_request_id IS NULL OR p_challenge IS NULL THEN
    RETURN private.generic_fail(0);
  END IF;

  SELECT * INTO ch FROM private.punch_challenges
  WHERE request_id = p_request_id
  ORDER BY created_at DESC
  LIMIT 1
  FOR UPDATE;
  IF NOT FOUND OR ch.challenge_digest IS DISTINCT FROM private.token_digest(p_challenge) THEN
    RETURN private.generic_fail(0);
  END IF;

  SELECT * INTO emp FROM public.employees WHERE company_id = ch.company_id AND id = ch.employee_id FOR UPDATE;
  SELECT * INTO secret FROM public.employee_secrets WHERE company_id = ch.company_id AND employee_id = ch.employee_id;
  IF secret.credential_version IS DISTINCT FROM ch.credential_version THEN
    RETURN jsonb_build_object('ok', false, 'error', 'challenge_invalid');
  END IF;
  IF ch.expires_at <= now() AND ch.consumed_at IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'challenge_expired');
  END IF;

  SELECT * INTO existing FROM public.punch_attempts WHERE request_id = p_request_id;
  IF FOUND AND existing.result = 'accepted' THEN
    SELECT * INTO punch FROM public.punches WHERE company_id = emp.company_id AND attempt_id = existing.id;
    RETURN jsonb_build_object(
      'ok', true, 'accepted', true, 'replay', true,
      'request_id', p_request_id, 'punch_id', punch.id,
      'action', punch.action, 'occurred_at', punch.occurred_at
    );
  END IF;

  sh := private.ensure_shift(emp.company_id, emp.id, occurred);
  SELECT * INTO asg FROM public.assignments
  WHERE company_id = emp.company_id AND id = sh.assignment_id;
  sess := private.current_session(emp.company_id, sh.branch_id, occurred);
  IF sess.id IS NOT NULL THEN
    pol := private.latest_policy(emp.company_id, sess.id);
  END IF;
  IF pol.id IS DISTINCT FROM ch.policy_id AND ch.policy_id IS NOT NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'policy_changed');
  END IF;

  session_stopped := sess.id IS NOT NULL AND sess.state = 'stopped';
  session_live := sess.id IS NOT NULL AND sess.state = 'active' AND sess.validity @> occurred;
  in_service := asg.active_dates @> private.cairo_date(occurred) AND emp.archived_at IS NULL;
  open_i := private.open_interval_for(emp.company_id, emp.id);

  last_ok := private.last_success_at(emp.company_id, emp.id);
  IF last_ok IS NOT NULL AND occurred < last_ok + interval '5 minutes' THEN
    INSERT INTO public.punch_attempts (
      company_id, request_id, employee_id, branch_id, policy_id, action, result, reason_code, received_at, credential_version
    ) VALUES (
      emp.company_id, p_request_id, emp.id, sh.branch_id, pol.id, ch.action, 'rejected', 'cooldown', occurred, secret.credential_version
    );
    UPDATE private.punch_challenges SET consumed_at = now() WHERE id = ch.id;
    RETURN jsonb_build_object('ok', false, 'error', 'cooldown');
  END IF;

  IF session_stopped OR (ch.action = 'IN' AND (NOT in_service OR NOT session_live))
     OR (ch.action = 'OUT' AND NOT session_live AND (session_stopped OR open_i.id IS NULL)) THEN
    reason := CASE
      WHEN session_stopped THEN 'session_stopped'
      WHEN ch.action = 'IN' THEN 'in_not_allowed'
      ELSE 'out_not_allowed'
    END;
    INSERT INTO public.punch_attempts (
      company_id, request_id, employee_id, branch_id, policy_id, action, result, reason_code, received_at, credential_version
    ) VALUES (
      emp.company_id, p_request_id, emp.id, sh.branch_id, pol.id, ch.action, 'rejected', reason, occurred, secret.credential_version
    );
    UPDATE private.punch_challenges SET consumed_at = now() WHERE id = ch.id;
    RETURN jsonb_build_object('ok', false, 'error', reason);
  END IF;

  IF coalesce(pol.requires_qr, false) THEN
    IF p_branch_token IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.branch_tokens t
      WHERE t.company_id = emp.company_id AND t.branch_id = sh.branch_id
        AND t.token_digest = private.token_digest(p_branch_token) AND t.revoked_at IS NULL
    ) THEN
      INSERT INTO public.punch_attempts (
        company_id, request_id, employee_id, branch_id, policy_id, action, result, reason_code, received_at, credential_version
      ) VALUES (
        emp.company_id, p_request_id, emp.id, sh.branch_id, pol.id, ch.action, 'rejected', 'qr_mismatch', occurred, secret.credential_version
      );
      UPDATE private.punch_challenges SET consumed_at = now() WHERE id = ch.id;
      RETURN jsonb_build_object('ok', false, 'error', 'qr_mismatch');
    END IF;
  END IF;

  IF coalesce(pol.requires_location, false) THEN
    IF p_lat IS NULL OR p_lng IS NULL OR p_accuracy_m IS NULL OR p_measured_at IS NULL THEN
      RETURN jsonb_build_object('ok', false, 'error', 'location_required');
    END IF;
    age_s := EXTRACT(EPOCH FROM (occurred - p_measured_at));
    dist := private.haversine_m(p_lat, p_lng, pol.lat, pol.lng);
    IF age_s < 0 OR age_s > 60 THEN
      verdict := 'rejected';
      reason := 'location_stale';
    ELSIF dist > 50 THEN
      verdict := 'rejected';
      reason := 'location_outside';
    ELSE
      verdict := 'accepted';
      reason := NULL;
    END IF;
  END IF;

  INSERT INTO public.punch_attempts (
    company_id, request_id, employee_id, branch_id, policy_id, action, result, reason_code, received_at, credential_version
  ) VALUES (
    emp.company_id, p_request_id, emp.id, sh.branch_id, pol.id, ch.action,
    CASE WHEN verdict = 'rejected' THEN 'rejected' ELSE 'accepted' END,
    reason, occurred, secret.credential_version
  ) RETURNING id INTO attempt_id;

  IF coalesce(pol.requires_location, false) THEN
    INSERT INTO public.location_evidence (
      company_id, attempt_id, lat, lng, accuracy_m, measured_at, distance_m, verdict, reason_code
    ) VALUES (
      emp.company_id, attempt_id, p_lat, p_lng, p_accuracy_m, p_measured_at, dist, verdict, reason
    );
  END IF;

  IF verdict = 'rejected' THEN
    UPDATE private.punch_challenges SET consumed_at = now() WHERE id = ch.id;
    RETURN jsonb_build_object('ok', false, 'error', reason, 'distance_m', dist);
  END IF;

  INSERT INTO public.punches (
    company_id, employee_id, branch_id, assignment_id, shift_id, attempt_id, action, occurred_at, source
  ) VALUES (
    emp.company_id, emp.id, sh.branch_id, sh.assignment_id, sh.id, attempt_id, ch.action, occurred, 'self'
  ) RETURNING id INTO punch_id;

  PERFORM private.rebuild_shift(emp.company_id, sh.id);
  PERFORM private.bump_period(emp.company_id, sh.branch_id, sh.workday);
  UPDATE private.punch_challenges SET consumed_at = now() WHERE id = ch.id;

  RETURN jsonb_build_object(
    'ok', true, 'accepted', true,
    'request_id', p_request_id, 'punch_id', punch_id,
    'action', ch.action, 'occurred_at', occurred
  );
END;
$$;

-- Manager RPCs (SECURITY INVOKER, ownership via auth.uid()).
CREATE OR REPLACE FUNCTION public.manage_organization(
  p_company_id uuid,
  p_level text,
  p_payload jsonb,
  p_expected_version integer DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  uid uuid;
  new_id uuid;
  rec record;
BEGIN
  IF p_level = 'company' AND p_company_id IS NULL THEN
    uid := (SELECT auth.uid());
    IF uid IS NULL THEN
      RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
    END IF;
    INSERT INTO public.companies (owner_id, name)
    VALUES (uid, p_payload->>'name')
    RETURNING id INTO new_id;
    PERFORM private.append_audit(new_id, uid, 'company', new_id::text, 'create', NULL, NULL, p_payload);
    RETURN jsonb_build_object('id', new_id, 'version', 1);
  END IF;

  uid := private.require_owner(p_company_id);

  IF p_level = 'company' THEN
    UPDATE public.companies
    SET name = coalesce(p_payload->>'name', name),
        archived_at = CASE WHEN p_payload ? 'archived' AND (p_payload->>'archived')::boolean THEN now() ELSE archived_at END,
        version = version + 1,
        updated_at = now()
    WHERE id = p_company_id AND (p_expected_version IS NULL OR version = p_expected_version)
    RETURNING id, version INTO rec;
    IF rec.id IS NULL THEN
      RAISE EXCEPTION 'version_conflict' USING ERRCODE = 'P0001';
    END IF;
    RETURN jsonb_build_object('id', rec.id, 'version', rec.version);
  ELSIF p_level = 'branch' THEN
    IF p_payload ? 'id' THEN
      UPDATE public.branches
      SET name = coalesce(p_payload->>'name', name),
          latitude = CASE WHEN p_payload ? 'latitude' THEN (p_payload->>'latitude')::double precision ELSE latitude END,
          longitude = CASE WHEN p_payload ? 'longitude' THEN (p_payload->>'longitude')::double precision ELSE longitude END,
          location_required = CASE WHEN p_payload ? 'location_required' THEN (p_payload->>'location_required')::boolean ELSE location_required END,
          version = version + 1,
          updated_at = now()
      WHERE company_id = p_company_id AND id = (p_payload->>'id')::uuid
        AND (p_expected_version IS NULL OR version = p_expected_version)
      RETURNING id, version INTO rec;
      IF rec.id IS NULL THEN RAISE EXCEPTION 'version_conflict'; END IF;
      RETURN jsonb_build_object('id', rec.id, 'version', rec.version);
    END IF;
    INSERT INTO public.branches (company_id, name, latitude, longitude, location_required)
    VALUES (
      p_company_id, p_payload->>'name',
      (p_payload->>'latitude')::double precision,
      (p_payload->>'longitude')::double precision,
      coalesce((p_payload->>'location_required')::boolean, false)
    ) RETURNING id INTO new_id;
    RETURN jsonb_build_object('id', new_id, 'version', 1);
  ELSIF p_level = 'department' THEN
    INSERT INTO public.departments (company_id, branch_id, name)
    VALUES (p_company_id, (p_payload->>'branch_id')::uuid, p_payload->>'name')
    RETURNING id INTO new_id;
    RETURN jsonb_build_object('id', new_id, 'version', 1);
  END IF;
  RAISE EXCEPTION 'invalid_level';
END;
$$;

CREATE OR REPLACE FUNCTION public.save_employee(
  p_company_id uuid,
  p_payload jsonb,
  p_expected_version integer DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  emp_id uuid;
  code text;
  pin text;
  rec record;
BEGIN
  IF p_payload ? 'id' THEN
    emp_id := (p_payload->>'id')::uuid;
    UPDATE public.employees
    SET name = coalesce(p_payload->>'name', name),
        archived_at = CASE
          WHEN p_payload ? 'archived' AND (p_payload->>'archived')::boolean THEN now()
          WHEN p_payload ? 'archived' AND NOT (p_payload->>'archived')::boolean THEN NULL
          ELSE archived_at
        END,
        version = version + 1,
        updated_at = now()
    WHERE company_id = p_company_id AND id = emp_id
      AND (p_expected_version IS NULL OR version = p_expected_version)
    RETURNING id, employee_code, version INTO rec;
    IF rec.id IS NULL THEN RAISE EXCEPTION 'version_conflict'; END IF;
    PERFORM private.append_audit(p_company_id, uid, 'employee', emp_id::text, 'update', NULL, NULL, p_payload - 'pin');
    RETURN jsonb_build_object('id', rec.id, 'employee_code', rec.employee_code, 'version', rec.version);
  END IF;

  code := coalesce(nullif(p_payload->>'employee_code', ''), private.random_employee_code());
  pin := private.random_pin();
  INSERT INTO public.employees (company_id, employee_code, name)
  VALUES (p_company_id, code, p_payload->>'name')
  RETURNING id INTO emp_id;
  INSERT INTO public.employee_secrets (company_id, employee_id, pin_hash, credential_version)
  VALUES (p_company_id, emp_id, private.hash_pin(pin), 1);
  IF p_payload ? 'branch_id' THEN
    INSERT INTO public.assignments (company_id, employee_id, branch_id, department_id, active_dates, entry_reason)
    VALUES (
      p_company_id, emp_id, (p_payload->>'branch_id')::uuid,
      (p_payload->>'department_id')::uuid,
      daterange(coalesce((p_payload->>'start_on')::date, private.cairo_date(now())), NULL, '[)'),
      'hire'
    );
  END IF;
  PERFORM private.append_audit(p_company_id, uid, 'employee', emp_id::text, 'create', NULL, NULL,
    jsonb_build_object('employee_code', code, 'name', p_payload->>'name'));
  RETURN jsonb_build_object('id', emp_id, 'employee_code', code, 'pin', pin, 'version', 1);
END;
$$;

CREATE OR REPLACE FUNCTION public.reset_pin(p_company_id uuid, p_employee_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  pin text;
  ver integer;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  pin := private.random_pin();
  UPDATE public.employee_secrets
  SET pin_hash = private.hash_pin(pin),
      credential_version = credential_version + 1,
      changed_at = now()
  WHERE company_id = p_company_id AND employee_id = p_employee_id
  RETURNING credential_version INTO ver;
  IF ver IS NULL THEN
    RAISE EXCEPTION 'not_found';
  END IF;
  UPDATE private.punch_challenges
  SET expires_at = now(), consumed_at = now()
  WHERE company_id = p_company_id AND employee_id = p_employee_id AND consumed_at IS NULL;
  PERFORM private.append_audit(p_company_id, uid, 'employee', p_employee_id::text, 'reset_pin', NULL, NULL,
    jsonb_build_object('credential_version', ver));
  RETURN jsonb_build_object('employee_id', p_employee_id, 'pin', pin, 'credential_version', ver);
END;
$$;

CREATE OR REPLACE FUNCTION public.preview_import(p_company_id uuid, p_rows jsonb)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  errors jsonb := '[]'::jsonb;
  r jsonb;
  i integer := 0;
  active_count integer;
  incoming integer := 0;
BEGIN
  SELECT count(*) INTO active_count FROM public.employees WHERE company_id = p_company_id AND archived_at IS NULL;
  FOR r IN SELECT value FROM jsonb_array_elements(p_rows) LOOP
    i := i + 1;
    incoming := incoming + 1;
    IF length(btrim(coalesce(r->>'name', ''))) = 0 THEN
      errors := errors || jsonb_build_object('row', i, 'error', 'name_required');
    END IF;
    IF r ? 'employee_code' AND EXISTS (SELECT 1 FROM public.employees e WHERE e.employee_code = r->>'employee_code') THEN
      errors := errors || jsonb_build_object('row', i, 'error', 'employee_code_taken');
    END IF;
  END LOOP;
  IF active_count + incoming > 100 THEN
    errors := errors || jsonb_build_object('row', 0, 'error', 'active_employee_cap');
  END IF;
  RETURN jsonb_build_object('ok', errors = '[]'::jsonb, 'errors', errors, 'preview_key', md5(p_rows::text || p_company_id::text));
END;
$$;

CREATE OR REPLACE FUNCTION public.commit_import(p_company_id uuid, p_rows jsonb, p_preview_key text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  preview jsonb;
  r jsonb;
  created jsonb := '[]'::jsonb;
  one jsonb;
BEGIN
  preview := public.preview_import(p_company_id, p_rows);
  IF preview->>'preview_key' IS DISTINCT FROM p_preview_key OR (preview->>'ok')::boolean IS NOT TRUE THEN
    RETURN preview;
  END IF;
  FOR r IN SELECT value FROM jsonb_array_elements(p_rows) LOOP
    one := public.save_employee(p_company_id, r, NULL);
    created := created || (one - 'pin');
  END LOOP;
  RETURN jsonb_build_object('ok', true, 'created', created);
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
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  cur public.assignments%ROWTYPE;
  tid uuid;
BEGIN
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

CREATE OR REPLACE FUNCTION public.save_schedule(
  p_company_id uuid,
  p_payload jsonb,
  p_expected_version integer DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  new_id uuid;
BEGIN
  INSERT INTO public.schedule_versions (
    company_id, branch_id, employee_id, active_dates, week_pattern, timezone
  ) VALUES (
    p_company_id,
    (p_payload->>'branch_id')::uuid,
    (p_payload->>'employee_id')::uuid,
    daterange((p_payload->>'start_on')::date, (p_payload->>'end_on')::date, '[)'),
    p_payload->'week_pattern',
    'Africa/Cairo'
  ) RETURNING id INTO new_id;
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
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  new_id uuid;
  conflict boolean;
BEGIN
  IF p_payload->>'kind' = 'mission' THEN
    SELECT EXISTS (
      SELECT 1 FROM public.exceptions e
      WHERE e.company_id = p_company_id
        AND e.workday = (p_payload->>'workday')::date
        AND e.kind IN ('holiday', 'rest')
        AND e.employee_id IS NOT DISTINCT FROM (p_payload->>'employee_id')::uuid
        AND e.branch_id IS NOT DISTINCT FROM (p_payload->>'branch_id')::uuid
    ) INTO conflict;
    IF conflict AND coalesce((p_payload->>'resolve_conflict')::boolean, false) IS NOT TRUE THEN
      RAISE EXCEPTION 'mission_conflict' USING ERRCODE = 'P0001';
    END IF;
  END IF;
  INSERT INTO public.exceptions (
    company_id, branch_id, employee_id, workday, kind, shift_override, reason
  ) VALUES (
    p_company_id,
    (p_payload->>'branch_id')::uuid,
    (p_payload->>'employee_id')::uuid,
    (p_payload->>'workday')::date,
    p_payload->>'kind',
    p_payload->'shift_override',
    p_payload->>'reason'
  ) RETURNING id INTO new_id;
  PERFORM private.append_audit(p_company_id, uid, 'exception', new_id::text, 'save', p_payload->>'reason', NULL, p_payload);
  RETURN jsonb_build_object('id', new_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.control_session(
  p_company_id uuid,
  p_branch_id uuid,
  p_action text,
  p_until timestamptz DEFAULT NULL,
  p_requires_qr boolean DEFAULT false,
  p_requires_location boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  sid uuid;
  br public.branches%ROWTYPE;
  until_at timestamptz := coalesce(p_until, 'infinity'::timestamptz);
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO br FROM public.branches WHERE company_id = p_company_id AND id = p_branch_id;
  IF p_action = 'start' THEN
    UPDATE public.sessions SET state = 'expired', updated_at = now()
    WHERE company_id = p_company_id AND branch_id = p_branch_id AND state = 'active';
    INSERT INTO public.sessions (company_id, branch_id, validity, state)
    VALUES (p_company_id, p_branch_id, tstzrange(now(), until_at, '[)'), 'active')
    RETURNING id INTO sid;
    INSERT INTO public.policy_versions (
      company_id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng
    ) VALUES (
      p_company_id, p_branch_id, sid, 1, p_requires_qr, p_requires_location OR br.location_required, br.latitude, br.longitude
    );
    PERFORM private.resolve_alert(p_company_id, 'session_end:' || p_branch_id::text);
    RETURN jsonb_build_object('session_id', sid, 'state', 'active');
  ELSIF p_action = 'stop' THEN
    UPDATE public.sessions
    SET state = 'stopped', stopped_at = now(), version = version + 1, updated_at = now()
    WHERE company_id = p_company_id AND branch_id = p_branch_id AND state = 'active'
    RETURNING id INTO sid;
    RETURN jsonb_build_object('session_id', sid, 'state', 'stopped');
  ELSIF p_action = 'resume' THEN
    UPDATE public.sessions
    SET state = 'active', stopped_at = NULL, version = version + 1, updated_at = now()
    WHERE company_id = p_company_id AND branch_id = p_branch_id AND state = 'stopped'
    RETURNING id INTO sid;
    RETURN jsonb_build_object('session_id', sid, 'state', 'active');
  END IF;
  RAISE EXCEPTION 'invalid_action';
END;
$$;

CREATE OR REPLACE FUNCTION public.rotate_qr(p_company_id uuid, p_branch_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  secret text;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  secret := encode(extensions.gen_random_bytes(24), 'hex');
  UPDATE public.branch_tokens
  SET revoked_at = now()
  WHERE company_id = p_company_id AND branch_id = p_branch_id AND revoked_at IS NULL;
  INSERT INTO public.branch_tokens (company_id, branch_id, token_digest)
  VALUES (p_company_id, p_branch_id, private.token_digest(secret));
  PERFORM private.append_audit(p_company_id, uid, 'branch_token', p_branch_id::text, 'rotate', NULL, NULL, '{"rotated":true}'::jsonb);
  RETURN jsonb_build_object('branch_id', p_branch_id, 'token', secret);
END;
$$;

CREATE OR REPLACE FUNCTION public.read_dashboard(p_company_id uuid, p_branch_id uuid DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  open_alerts integer;
BEGIN
  PERFORM private.recover_due_work(p_company_id);
  SELECT count(*) INTO open_alerts
  FROM public.alerts
  WHERE company_id = p_company_id
    AND resolved_at IS NULL
    AND (p_branch_id IS NULL OR branch_id = p_branch_id);
  RETURN jsonb_build_object(
    'company_id', p_company_id,
    'open_alerts', open_alerts,
    'generated_at', now()
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.list_alerts(p_company_id uuid, p_branch_id uuid DEFAULT NULL)
RETURNS SETOF public.alerts
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  PERFORM private.require_owner(p_company_id);
  PERFORM private.recover_due_work(p_company_id);
  RETURN QUERY
  SELECT * FROM public.alerts
  WHERE company_id = p_company_id
    AND (p_branch_id IS NULL OR branch_id = p_branch_id)
  ORDER BY raised_at DESC;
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
  IF p.version IS DISTINCT FROM p_expected_version THEN
    RAISE EXCEPTION 'version_conflict' USING ERRCODE = 'P0001';
  END IF;
  SELECT * INTO sh FROM public.shift_instances WHERE company_id = p_company_id AND id = p.shift_id;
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
  RETURN jsonb_build_object('punch_id', p_punch_id, 'revision', rev, 'version', p.version + 1);
END;
$$;

CREATE OR REPLACE FUNCTION public.manual_punch(
  p_company_id uuid,
  p_employee_id uuid,
  p_action text,
  p_occurred_at timestamptz,
  p_reason text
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
  sh := private.ensure_shift(p_company_id, p_employee_id, p_occurred_at);
  PERFORM private.bump_period(p_company_id, sh.branch_id, sh.workday);
  INSERT INTO public.punches (
    company_id, employee_id, branch_id, assignment_id, shift_id, action, occurred_at, source, actor_id, reason
  ) VALUES (
    p_company_id, p_employee_id, sh.branch_id, sh.assignment_id, sh.id, p_action, p_occurred_at, 'manual', uid, p_reason
  ) RETURNING id INTO pid;
  PERFORM private.rebuild_shift(p_company_id, sh.id);
  PERFORM private.append_audit(p_company_id, uid, 'punch', pid::text, 'manual', p_reason, NULL,
    jsonb_build_object('action', p_action, 'occurred_at', p_occurred_at));
  RETURN jsonb_build_object('punch_id', pid);
END;
$$;

CREATE OR REPLACE FUNCTION public.resolve_review(
  p_company_id uuid,
  p_review_id uuid,
  p_decision jsonb,
  p_reason text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  rv public.reviews%ROWTYPE;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  UPDATE public.reviews
  SET status = 'decided', decision = p_decision, decided_by = uid, decided_at = now(), reason = p_reason
  WHERE company_id = p_company_id AND id = p_review_id AND status = 'open'
  RETURNING * INTO rv;
  IF rv.id IS NULL THEN
    RAISE EXCEPTION 'not_found';
  END IF;
  PERFORM private.rebuild_shift(p_company_id, rv.shift_id);
  PERFORM private.append_audit(p_company_id, uid, 'review', p_review_id::text, 'resolve', p_reason, NULL, p_decision);
  RETURN jsonb_build_object('id', rv.id, 'status', 'decided');
END;
$$;

CREATE OR REPLACE FUNCTION private.filter_key(p_type text, p_filters jsonb)
RETURNS text
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT p_type || ':' || md5(coalesce(p_filters, '{}'::jsonb)::text);
$$;

CREATE OR REPLACE FUNCTION public.read_last_report(
  p_company_id uuid,
  p_report_type text,
  p_filters jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  run public.report_runs%ROWTYPE;
  stale boolean := false;
  current_versions jsonb;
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
  SELECT coalesce(jsonb_object_agg(bp.branch_id::text || ':' || bp.month_start::text, bp.source_version), '{}'::jsonb)
    INTO current_versions
  FROM public.branch_periods bp
  WHERE bp.company_id = p_company_id;
  stale := run.source_versions IS DISTINCT FROM current_versions;
  RETURN jsonb_build_object(
    'found', true,
    'run_id', run.id,
    'calculated_at', run.calculated_at,
    'row_count', run.row_count,
    'stale', stale,
    'source_versions', run.source_versions
  );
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
  fk text := private.filter_key(p_report_type, p_filters);
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (SELECT 1 FROM public.report_runs WHERE company_id = p_company_id AND request_id = p_request_id AND status = 'success') THEN
    RETURN public.read_last_report(p_company_id, p_report_type, p_filters);
  END IF;

  SELECT coalesce(jsonb_object_agg(bp.branch_id::text || ':' || bp.month_start::text, bp.source_version), '{}'::jsonb)
    INTO versions
  FROM public.branch_periods bp
  WHERE bp.company_id = p_company_id;

  BEGIN
    INSERT INTO public.report_runs (
      company_id, report_type, filters, filter_key, source_versions, initiated_by, request_id, status
    ) VALUES (
      p_company_id, p_report_type, p_filters, fk, versions, uid, p_request_id, 'success'
    ) RETURNING id INTO run_id;

    IF p_report_type = 'punches' THEN
      FOR rec IN
        SELECT p.id, e.employee_code, e.name, p.action, p.occurred_at, p.source
        FROM public.punches p
        JOIN public.employees e ON e.company_id = p.company_id AND e.id = p.employee_id
        WHERE p.company_id = p_company_id
          AND (p_filters->>'branch_id' IS NULL OR p.branch_id = (p_filters->>'branch_id')::uuid)
          AND (p_filters->>'employee_id' IS NULL OR p.employee_id = (p_filters->>'employee_id')::uuid)
        ORDER BY p.occurred_at, p.id
      LOOP
        n := n + 1;
        INSERT INTO public.report_rows (company_id, run_id, row_no, row_kind, payload)
        VALUES (p_company_id, run_id, n, 'punch', jsonb_build_object(
          'punch_id', rec.id, 'employee_code', rec.employee_code, 'name', rec.name,
          'action', rec.action, 'occurred_at', rec.occurred_at, 'source', rec.source
        ));
      END LOOP;
    ELSE
      FOR rec IN
        SELECT od.*, e.employee_code, e.name
        FROM public.operational_days od
        JOIN public.employees e ON e.company_id = od.company_id AND e.id = od.employee_id
        WHERE od.company_id = p_company_id
          AND (p_filters->>'branch_id' IS NULL OR od.branch_id = (p_filters->>'branch_id')::uuid)
          AND (p_filters->>'employee_id' IS NULL OR od.employee_id = (p_filters->>'employee_id')::uuid)
          AND (p_filters->>'from' IS NULL OR od.workday >= (p_filters->>'from')::date)
          AND (p_filters->>'to' IS NULL OR od.workday <= (p_filters->>'to')::date)
        ORDER BY od.workday, e.employee_code
      LOOP
        n := n + 1;
        INSERT INTO public.report_rows (company_id, run_id, row_no, row_kind, payload)
        VALUES (p_company_id, run_id, n, 'day', jsonb_build_object(
          'employee_code', rec.employee_code, 'name', rec.name, 'workday', rec.workday,
          'status', rec.status, 'partial', rec.partial, 'recorded', rec.recorded,
          'inside', rec.inside, 'shortfall', rec.shortfall, 'late', rec.late, 'early', rec.early, 'gap', rec.gap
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
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  run public.report_runs%ROWTYPE;
  rec record;
  csv text := E'\uFEFF';
  first boolean := true;
  k text;
  line text;
BEGIN
  SELECT * INTO run FROM public.report_runs
  WHERE company_id = p_company_id AND id = p_run_id AND status = 'success';
  IF NOT FOUND OR run.filters IS DISTINCT FROM p_filters THEN
    RAISE EXCEPTION 'report_mismatch';
  END IF;
  FOR rec IN
    SELECT payload FROM public.report_rows
    WHERE company_id = p_company_id AND run_id = p_run_id
    ORDER BY row_no
  LOOP
    IF first THEN
      SELECT string_agg(private.csv_cell(key), ',') INTO line FROM jsonb_object_keys(rec.payload) AS key;
      csv := csv || line || E'\n';
      first := false;
    END IF;
    line := '';
    FOR k IN SELECT jsonb_object_keys(rec.payload) LOOP
      IF line <> '' THEN line := line || ','; END IF;
      line := line || private.csv_cell(rec.payload->>k);
    END LOOP;
    csv := csv || line || E'\n';
  END LOOP;
  RETURN csv;
END;
$$;

CREATE OR REPLACE FUNCTION public.check_close(p_company_id uuid, p_branch_id uuid, p_month_start date)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  uid uuid := private.require_owner(p_company_id);
  blockers jsonb := '[]'::jsonb;
  rec record;
BEGIN
  PERFORM private.ensure_period(p_company_id, p_branch_id, p_month_start);
  FOR rec IN
    SELECT s.id, s.workday, s.ends_at
    FROM public.shift_instances s
    WHERE s.company_id = p_company_id AND s.branch_id = p_branch_id
      AND date_trunc('month', s.workday)::date = p_month_start
  LOOP
    IF rec.ends_at IS NOT NULL AND rec.ends_at > now() THEN
      blockers := blockers || jsonb_build_object('shift_id', rec.id, 'reason', 'shift_not_ended');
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
  RETURN jsonb_build_object('ok', blockers = '[]'::jsonb, 'blockers', blockers);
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
    'days', coalesce(jsonb_agg(to_jsonb(od)), '[]'::jsonb)
  ) INTO snap
  FROM public.operational_days od
  WHERE od.company_id = p_company_id AND od.branch_id = p_branch_id
    AND date_trunc('month', od.workday)::date = p_month_start;
  INSERT INTO public.closures (company_id, period_id, revision, source_version, closed_by, snapshot)
  VALUES (p_company_id, per.id, rev, per.source_version, uid, snap)
  RETURNING id INTO cid;
  UPDATE public.branch_periods SET state = 'closed' WHERE company_id = p_company_id AND id = per.id;
  PERFORM private.append_audit(p_company_id, uid, 'period', per.id::text, 'close', NULL, NULL, jsonb_build_object('revision', rev));
  RETURN jsonb_build_object('ok', true, 'closure_id', cid, 'revision', rev);
END;
$$;

CREATE OR REPLACE FUNCTION public.reopen_month(
  p_company_id uuid,
  p_closure_id uuid,
  p_reason text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  cl public.closures%ROWTYPE;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  IF length(btrim(coalesce(p_reason, ''))) = 0 THEN
    RAISE EXCEPTION 'reason_required';
  END IF;
  UPDATE public.closures
  SET reopened_by = uid, reopened_at = now(), reopen_reason = p_reason
  WHERE company_id = p_company_id AND id = p_closure_id AND reopened_at IS NULL
  RETURNING * INTO cl;
  UPDATE public.branch_periods SET state = 'open', source_version = source_version + 1
  WHERE company_id = p_company_id AND id = cl.period_id;
  PERFORM private.append_audit(p_company_id, uid, 'period', cl.period_id::text, 'reopen', p_reason, NULL, NULL);
  RETURN jsonb_build_object('ok', true);
END;
$$;

CREATE OR REPLACE FUNCTION private.apply_due_transfers(p_company_id uuid DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  tr public.transfers%ROWTYPE;
  today date := private.cairo_date(now());
  open_i public.intervals%ROWTYPE;
BEGIN
  FOR tr IN
    SELECT * FROM public.transfers
    WHERE state IN ('pending', 'blocked')
      AND effective_on <= today
      AND (p_company_id IS NULL OR company_id = p_company_id)
    FOR UPDATE
  LOOP
    open_i := private.open_interval_for(tr.company_id, tr.employee_id);
    IF open_i.id IS NOT NULL THEN
      UPDATE public.transfers SET state = 'blocked', blocked_reason = 'open_attendance', updated_at = now()
      WHERE company_id = tr.company_id AND id = tr.id;
      PERFORM private.raise_alert(tr.company_id, tr.to_branch_id, 'transfer_blocked', 'transfer:' || tr.id::text);
      CONTINUE;
    END IF;
    UPDATE public.assignments
    SET active_dates = daterange(lower(active_dates), tr.effective_on, '[)'), updated_at = now()
    WHERE company_id = tr.company_id AND id = tr.from_assignment_id
      AND (upper(active_dates) IS NULL OR upper(active_dates) > tr.effective_on);
    INSERT INTO public.assignments (company_id, employee_id, branch_id, department_id, active_dates, entry_reason)
    VALUES (tr.company_id, tr.employee_id, tr.to_branch_id, tr.to_department_id, daterange(tr.effective_on, NULL, '[)'), 'transfer');
    UPDATE public.transfers SET state = 'applied', blocked_reason = NULL, updated_at = now()
    WHERE company_id = tr.company_id AND id = tr.id;
    PERFORM private.resolve_alert(tr.company_id, 'transfer:' || tr.id::text);
  END LOOP;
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

  FOR sh IN
    SELECT * FROM public.shift_instances
    WHERE ends_at IS NOT NULL AND ends_at <= now()
      AND (p_company_id IS NULL OR company_id = p_company_id)
  LOOP
    IF EXISTS (
      SELECT 1 FROM public.intervals i
      WHERE i.company_id = sh.company_id AND i.shift_id = sh.id AND i.state = 'open'
    ) THEN
      PERFORM private.raise_alert(sh.company_id, sh.branch_id, 'missing_out', 'shift_end:' || sh.id::text);
      PERFORM private.rebuild_shift(sh.company_id, sh.id);
    END IF;
  END LOOP;
END;
$$;

-- Grants / revokes
DO $$
DECLARE
  fn text;
BEGIN
  FOREACH fn IN ARRAY ARRAY[
    'private.haversine_m(double precision,double precision,double precision,double precision)',
    'private.cairo_date(timestamptz)',
    'private.cairo_ts(date,time)',
    'private.us_between(timestamptz,timestamptz)',
    'private.token_digest(text)',
    'private.hash_pin(text)',
    'private.random_pin()',
    'private.random_employee_code()',
    'private.csv_cell(text)',
    'private.append_audit(uuid,uuid,text,text,text,text,jsonb,jsonb)',
    'private.ensure_period(uuid,uuid,date)',
    'private.bump_period(uuid,uuid,date)',
    'private.raise_alert(uuid,uuid,text,text)',
    'private.resolve_alert(uuid,text)',
    'private.open_review(uuid,uuid,text,text)',
    'private.merge_ranges(tstzrange[])',
    'private.sort_ranges(tstzrange[])',
    'private.range_len_us(tstzrange)',
    'private.intersect_len_us(tstzrange,tstzrange)',
    'private.compute_metrics(timestamptz,timestamptz,tstzrange[],text,boolean,bigint)',
    'private.effective_punches(uuid,uuid)',
    'private.next_shift_start(uuid,uuid,timestamptz)',
    'private.rebuild_shift(uuid,uuid)',
    'private.pattern_day(jsonb,date)',
    'private.resolve_schedule(uuid,uuid,uuid,date)',
    'private.classify_day(uuid,uuid,uuid,date,jsonb)',
    'private.ensure_shift(uuid,uuid,timestamptz)',
    'private.current_session(uuid,uuid,timestamptz)',
    'private.latest_policy(uuid,uuid)',
    'private.last_success_at(uuid,uuid)',
    'private.open_interval_for(uuid,uuid)',
    'private.rate_locked(text)',
    'private.rate_fail(text)',
    'private.rate_clear(text)',
    'private.generic_fail(integer)',
    'private.filter_key(text,jsonb)',
    'private.apply_due_transfers(uuid)',
    'private.recover_due_work(uuid)',
    'private.require_owner(uuid)',
    'private.owns_company(uuid)'
  ]
  LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC', fn);
  END LOOP;
END;
$$;

GRANT EXECUTE ON FUNCTION private.owns_company(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.require_owner(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.recover_due_work(uuid) TO authenticated, service_role, postgres;
GRANT EXECUTE ON FUNCTION private.append_audit(uuid,uuid,text,text,text,text,jsonb,jsonb) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.hash_pin(text) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.random_pin() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.random_employee_code() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.compute_metrics(timestamptz,timestamptz,tstzrange[],text,boolean,bigint) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.haversine_m(double precision,double precision,double precision,double precision) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.cairo_ts(date,time) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.cairo_date(timestamptz) TO postgres, service_role;

REVOKE ALL ON FUNCTION public.employee_prepare_punch(uuid,text,text,text,text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.employee_record_punch(uuid,text,text,double precision,double precision,double precision,timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.employee_prepare_punch(uuid,text,text,text,text) TO service_role;
GRANT EXECUTE ON FUNCTION public.employee_record_punch(uuid,text,text,double precision,double precision,double precision,timestamptz) TO service_role;

GRANT EXECUTE ON FUNCTION public.manage_organization(uuid,text,jsonb,integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_employee(uuid,jsonb,integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reset_pin(uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.preview_import(uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.commit_import(uuid,jsonb,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.change_assignment(uuid,uuid,uuid,date,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_schedule(uuid,jsonb,integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_exception(uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.control_session(uuid,uuid,text,timestamptz,boolean,boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.rotate_qr(uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.read_dashboard(uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_alerts(uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.amend_punch(uuid,uuid,integer,text,timestamptz,boolean,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.manual_punch(uuid,uuid,text,timestamptz,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_review(uuid,uuid,jsonb,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.read_last_report(uuid,text,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.refresh_report(uuid,text,jsonb,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.export_csv(uuid,uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.check_close(uuid,uuid,date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.close_month(uuid,uuid,date,bigint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reopen_month(uuid,uuid,text) TO authenticated;

-- save_employee inserts secrets; INVOKER cannot write employee_secrets. Use definer wrapper.
ALTER FUNCTION public.save_employee(uuid,jsonb,integer) SECURITY DEFINER;
ALTER FUNCTION public.save_employee(uuid,jsonb,integer) SET search_path = '';
ALTER FUNCTION public.preview_import(uuid,jsonb) SECURITY DEFINER;
ALTER FUNCTION public.commit_import(uuid,jsonb,text) SECURITY DEFINER;
ALTER FUNCTION public.change_assignment(uuid,uuid,uuid,date,uuid,text) SECURITY DEFINER;
ALTER FUNCTION public.manage_organization(uuid,text,jsonb,integer) SECURITY DEFINER;
ALTER FUNCTION public.save_schedule(uuid,jsonb,integer) SECURITY DEFINER;
ALTER FUNCTION public.save_exception(uuid,jsonb) SECURITY DEFINER;
ALTER FUNCTION public.read_dashboard(uuid,uuid) SECURITY DEFINER;
ALTER FUNCTION public.list_alerts(uuid,uuid) SECURITY DEFINER;
ALTER FUNCTION public.read_last_report(uuid,text,jsonb) SECURITY DEFINER;
ALTER FUNCTION public.export_csv(uuid,uuid,jsonb) SECURITY DEFINER;
ALTER FUNCTION public.check_close(uuid,uuid,date) SECURITY DEFINER;

REVOKE ALL ON FUNCTION public.manage_organization(uuid,text,jsonb,integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.save_employee(uuid,jsonb,integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reset_pin(uuid,uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.read_dashboard(uuid,uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.refresh_report(uuid,text,jsonb,uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.close_month(uuid,uuid,date,bigint) FROM PUBLIC, anon;
