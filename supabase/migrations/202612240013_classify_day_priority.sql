-- Day classification priority: holiday, weekly rest, personal leave, then work.
-- Rollback: restore private.classify_day from 202612240005_rpc.sql.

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

  day_kind := 'work';
  start_local := (dayj->>'start')::time;
  end_local := (dayj->>'end')::time;
  snapshot := jsonb_build_object('source', 'week_pattern', 'day', dayj);
  RETURN NEXT;
END;
$$;
