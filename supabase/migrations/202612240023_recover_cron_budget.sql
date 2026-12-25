-- Keep the minute recovery job from holding punch locks while it backfills history.
-- Explicit recover_due_work still fills every missing due day for tests and dashboard reads.
-- Do not rewrite earlier applied migrations.

CREATE OR REPLACE FUNCTION private.recover_recent_work(p_company_id uuid DEFAULT NULL)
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
  LOOP
    d := greatest(coalesce(lower(asg.active_dates), today), today - 1);
    last_day := least(today, coalesce(upper(asg.active_dates) - 1, today));
    WHILE d <= last_day LOOP
      PERFORM private.materialize_due_day(asg.company_id, asg.employee_id, d);
      d := d + 1;
    END LOOP;
  END LOOP;

  FOR sh IN
    SELECT s.* FROM public.shift_instances s
    WHERE (p_company_id IS NULL OR s.company_id = p_company_id)
      AND s.workday >= today - 1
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

CREATE OR REPLACE FUNCTION private.recover_history_batch(
  p_company_id uuid DEFAULT NULL,
  p_limit integer DEFAULT 250
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  asg public.assignments%ROWTYPE;
  today date := private.cairo_date(now());
  d date;
  last_day date;
  done integer := 0;
BEGIN
  FOR asg IN
    SELECT * FROM public.assignments
    WHERE (p_company_id IS NULL OR company_id = p_company_id)
  LOOP
    d := coalesce(lower(asg.active_dates), today);
    last_day := least(today - 2, coalesce(upper(asg.active_dates) - 1, today - 2));
    WHILE d <= last_day LOOP
      IF NOT EXISTS (
        SELECT 1
        FROM public.operational_days od
        WHERE od.company_id = asg.company_id
          AND od.employee_id = asg.employee_id
          AND od.workday = d
      ) THEN
        PERFORM private.materialize_due_day(asg.company_id, asg.employee_id, d);
        done := done + 1;
        IF done >= p_limit THEN
          RETURN done;
        END IF;
      END IF;
      d := d + 1;
    END LOOP;
  END LOOP;
  RETURN done;
END;
$$;

CREATE OR REPLACE FUNCTION private.recover_due_work_job()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  PERFORM private.recover_recent_work(NULL);
  PERFORM private.recover_history_batch(NULL, 250);
END;
$$;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.unschedule(jobid)
    FROM cron.job
    WHERE jobname = 'dawam-recover-due-work';

    PERFORM cron.schedule(
      'dawam-recover-due-work',
      '* * * * *',
      $cron$SELECT private.recover_due_work_job()$cron$
    );
  END IF;
EXCEPTION
  WHEN undefined_table THEN
    RAISE NOTICE 'cron.job unavailable; recovery remains callable from dashboard reads';
  WHEN OTHERS THEN
    RAISE NOTICE 'cron schedule skipped: %', SQLERRM;
END;
$$;

GRANT EXECUTE ON FUNCTION private.recover_recent_work(uuid) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.recover_history_batch(uuid, integer) TO postgres, service_role;
GRANT EXECUTE ON FUNCTION private.recover_due_work_job() TO postgres, service_role;
REVOKE ALL ON FUNCTION private.recover_recent_work(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.recover_history_batch(uuid, integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION private.recover_due_work_job() FROM PUBLIC, anon, authenticated;
