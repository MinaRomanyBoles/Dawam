BEGIN;
SELECT plan(10);

SELECT is(private.csv_duration('7200000000'), '02:00', 'CSV durations export as HH:MM');
SELECT is(private.csv_duration('90000000000'), '25:00', 'CSV durations keep totals over 24 hours');
SELECT is(has_function_privilege('anon', 'public.reopen_month(uuid, uuid, text, integer)', 'EXECUTE'), false, 'anon cannot reopen');
SELECT is(has_function_privilege('authenticated', 'public.reopen_month(uuid, uuid, text, integer)', 'EXECUTE'), true, 'authenticated can reopen with revision');
SELECT is(has_function_privilege('authenticated', 'public.save_exceptions_bulk(uuid, jsonb)', 'EXECUTE'), true, 'authenticated can save bulk exceptions');
SELECT is(has_function_privilege('anon', 'public.list_alert_details(uuid, uuid)', 'EXECUTE'), false, 'anon cannot list alert details');
SELECT is(has_function_privilege('authenticated', 'public.list_employee_punches(uuid, uuid)', 'EXECUTE'), true, 'authenticated can list employee punches');
SELECT is(has_function_privilege('anon', 'public.save_schedules_bulk(uuid, jsonb)', 'EXECUTE'), false, 'anon cannot save bulk schedules');
SELECT is(has_function_privilege('authenticated', 'public.save_schedules_bulk(uuid, jsonb)', 'EXECUTE'), true, 'authenticated can save bulk schedules');
SELECT ok(
  pg_get_functiondef('public.employee_record_punch(uuid, text, text, double precision, double precision, double precision, timestamptz)'::regprocedure)
    LIKE '%p_accuracy_m > 25%',
  'record punch rejects accuracy worse than 25 meters'
);

SELECT * FROM finish();
ROLLBACK;
