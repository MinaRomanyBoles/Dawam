-- Keep recovery idempotent when an older unmatched IN is still marked open,
-- and disambiguate save_exception day variables.

CREATE OR REPLACE FUNCTION private.settle_stale_open_intervals(
  p_company_id uuid,
  p_employee_id uuid,
  p_keep_shift_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  rec public.intervals%ROWTYPE;
BEGIN
  FOR rec IN
    SELECT * FROM public.intervals
    WHERE company_id = p_company_id
      AND employee_id = p_employee_id
      AND state = 'open'
      AND shift_id IS DISTINCT FROM p_keep_shift_id
  LOOP
    IF NOT private.open_interval_eligible(p_company_id, p_employee_id, now()) THEN
      UPDATE public.intervals
      SET state = 'missing_out'
      WHERE company_id = rec.company_id AND id = rec.id;
      PERFORM private.open_review(p_company_id, rec.shift_id, 'missing_out', 'missing_out:' || rec.entry_id::text);
    END IF;
  END LOOP;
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
BEGIN
  SELECT * INTO sh FROM public.shift_instances WHERE company_id = p_company_id AND id = p_shift_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;

  PERFORM private.settle_stale_open_intervals(p_company_id, sh.employee_id, p_shift_id);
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
  IF v_branch IS NOT NULL THEN
    PERFORM private.bump_period(p_company_id, v_branch, v_workday);
  END IF;
  PERFORM private.append_audit(p_company_id, uid, 'exception', new_id::text, 'save', p_payload->>'reason', NULL, p_payload);
  RETURN jsonb_build_object('id', new_id);
END;
$$;

GRANT EXECUTE ON FUNCTION public.save_exception(uuid, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION private.settle_stale_open_intervals(uuid, uuid, uuid) TO postgres, service_role;
