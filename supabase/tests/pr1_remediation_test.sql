BEGIN;
SELECT plan(8);

SELECT ok(
  NOT has_table_privilege('authenticated', 'public.location_evidence', 'SELECT'),
  'authenticated cannot select raw location evidence'
);
SELECT ok(
  NOT has_table_privilege('authenticated', 'public.punch_attempts', 'SELECT'),
  'authenticated cannot select raw punch attempts'
);
SELECT ok(
  NOT has_table_privilege('authenticated', 'public.employees', 'INSERT'),
  'authenticated cannot insert employees directly'
);
SELECT ok(
  has_function_privilege('authenticated', 'public.current_qr(uuid,uuid)', 'EXECUTE'),
  'owner can read current QR metadata'
);
SELECT ok(
  has_function_privilege('authenticated', 'public.issue_qr(uuid,uuid)', 'EXECUTE'),
  'owner can issue the first QR'
);
SELECT ok(
  has_function_privilege('service_role', 'public.employee_recover_punch(uuid,text,text,text)', 'EXECUTE'),
  'recover remains service-only'
);
SELECT ok(
  NOT has_function_privilege('authenticated', 'public.employee_recover_punch(uuid,text,text,text)', 'EXECUTE'),
  'managers cannot execute recover'
);
SELECT ok(
  EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'read_report_rows'
  ),
  'paged report reader exists'
);

SELECT * FROM finish();
ROLLBACK;
