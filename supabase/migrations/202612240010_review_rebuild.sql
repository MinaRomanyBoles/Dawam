-- Forward fix: reopen-safe review settlement after rebuild, and example-4 late_manual.
-- Rollback: restore private.rebuild_shift and private.open_review from 202612240005_rpc.sql.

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
    WHERE company_id = p_company_id AND source_key = p_source_key
  ) THEN
    RETURN;
  END IF;
  INSERT INTO public.reviews (company_id, shift_id, kind, source_key, status)
  VALUES (p_company_id, p_shift_id, p_kind, p_source_key, 'open');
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
