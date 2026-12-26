DO $$
DECLARE
  cid uuid;
BEGIN
  FOR cid IN SELECT id FROM public.companies WHERE name LIKE 'ACC-LIVE-%' OR name LIKE 'ACC-HTTP-%'
  LOOP
    DELETE FROM public.report_rows WHERE company_id = cid;
    DELETE FROM public.report_runs WHERE company_id = cid;
    DELETE FROM public.closures WHERE company_id = cid;
    DELETE FROM public.branch_periods WHERE company_id = cid;
    DELETE FROM public.alerts WHERE company_id = cid;
    DELETE FROM public.audit_events WHERE company_id = cid;
    DELETE FROM public.operational_days WHERE company_id = cid;
    DELETE FROM public.reviews WHERE company_id = cid;
    DELETE FROM public.intervals WHERE company_id = cid;
    DELETE FROM public.punch_revisions WHERE company_id = cid;
    DELETE FROM public.location_evidence WHERE company_id = cid;
    DELETE FROM public.punches WHERE company_id = cid;
    DELETE FROM public.punch_attempts WHERE company_id = cid;
    DELETE FROM public.policy_versions WHERE company_id = cid;
    DELETE FROM public.sessions WHERE company_id = cid;
    DELETE FROM public.branch_tokens WHERE company_id = cid;
    DELETE FROM public.exceptions WHERE company_id = cid;
    DELETE FROM public.transfers WHERE company_id = cid;
    DELETE FROM public.shift_instances WHERE company_id = cid;
    DELETE FROM public.assignments WHERE company_id = cid;
    DELETE FROM public.schedule_versions WHERE company_id = cid;
    DELETE FROM public.employee_secrets WHERE company_id = cid;
    DELETE FROM public.employees WHERE company_id = cid;
    DELETE FROM public.departments WHERE company_id = cid;
    DELETE FROM public.branches WHERE company_id = cid;
    DELETE FROM public.companies WHERE id = cid;
  END LOOP;
  DELETE FROM auth.identities WHERE user_id IN (
    SELECT id FROM auth.users
    WHERE email LIKE 'acc-live-%@example.test' OR email LIKE 'acc-http-%@example.test'
  );
  DELETE FROM auth.users
  WHERE email LIKE 'acc-live-%@example.test' OR email LIKE 'acc-http-%@example.test';
END $$;
