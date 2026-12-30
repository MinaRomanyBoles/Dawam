-- Follow-up for remaining Phase 1/2 correctness after 034-038.
-- Forward-only. Do not edit applied migrations 001-038.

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
  from_branch uuid;
  closed boolean;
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
    SELECT a.branch_id INTO from_branch
    FROM public.assignments a
    WHERE a.company_id = tr.company_id AND a.id = tr.from_assignment_id;
    SELECT EXISTS (
      SELECT 1 FROM public.branch_periods bp
      WHERE bp.company_id = tr.company_id
        AND bp.month_start = date_trunc('month', tr.effective_on)::date
        AND bp.state = 'closed'
        AND (bp.branch_id = from_branch OR bp.branch_id = tr.to_branch_id)
    ) INTO closed;
    IF closed THEN
      UPDATE public.transfers SET state = 'blocked', blocked_reason = 'period_closed', updated_at = now()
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

REVOKE ALL ON FUNCTION private.apply_due_transfers(uuid) FROM PUBLIC, anon, authenticated;
