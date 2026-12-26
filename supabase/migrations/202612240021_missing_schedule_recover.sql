-- Keep assigned days with a missing schedule under review even when no punches exist.
-- Do not rewrite earlier applied migrations.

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
