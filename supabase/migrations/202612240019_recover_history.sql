-- Recover every missing due day in the assignment history, not only the last 62 days.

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
  LOOP
    d := coalesce(lower(asg.active_dates), today);
    last_day := least(today, coalesce(upper(asg.active_dates) - 1, today));
    WHILE d <= last_day LOOP
      IF NOT EXISTS (
        SELECT 1
        FROM public.operational_days od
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

GRANT EXECUTE ON FUNCTION private.recover_due_work(uuid) TO postgres, service_role;
