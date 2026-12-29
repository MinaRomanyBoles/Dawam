BEGIN;
SELECT plan(21);

-- T16 role/scope matrix: anon cannot execute any manager RPC or service-only punch RPC.
SELECT is(has_function_privilege('anon', 'public.amend_punch(uuid, uuid, integer, text, timestamptz, boolean, text)', 'EXECUTE'), false, 'anon cannot execute amend_punch');
SELECT is(has_function_privilege('anon', 'public.check_close(uuid, uuid, date)', 'EXECUTE'), false, 'anon cannot execute check_close');
SELECT is(has_function_privilege('anon', 'public.close_month(uuid, uuid, date, bigint)', 'EXECUTE'), false, 'anon cannot execute close_month');
SELECT is(has_function_privilege('anon', 'public.commit_import(uuid, jsonb, text, uuid)', 'EXECUTE'), false, 'anon cannot execute commit_import');
SELECT is(has_function_privilege('anon', 'public.control_session(uuid, uuid, text, timestamptz, boolean, boolean)', 'EXECUTE'), false, 'anon cannot execute control_session');
SELECT is(has_function_privilege('anon', 'public.export_csv(uuid, uuid, jsonb)', 'EXECUTE'), false, 'anon cannot execute export_csv');
SELECT is(has_function_privilege('anon', 'public.list_alerts(uuid, uuid)', 'EXECUTE'), false, 'anon cannot execute list_alerts');
SELECT is(has_function_privilege('anon', 'public.manual_punch(uuid, uuid, text, timestamptz, text, uuid, uuid, uuid, integer)', 'EXECUTE'), false, 'anon cannot execute manual_punch');
SELECT is(has_function_privilege('anon', 'public.preview_import(uuid, jsonb, uuid)', 'EXECUTE'), false, 'anon cannot execute preview_import');
SELECT is(has_function_privilege('anon', 'public.read_last_report(uuid, text, jsonb)', 'EXECUTE'), false, 'anon cannot execute read_last_report');
SELECT is(has_function_privilege('anon', 'public.refresh_report(uuid, text, jsonb, uuid)', 'EXECUTE'), false, 'anon cannot execute refresh_report');
SELECT is(has_function_privilege('anon', 'public.reopen_month(uuid, uuid, text, integer)', 'EXECUTE'), false, 'anon cannot execute reopen_month');
SELECT is(has_function_privilege('anon', 'public.resolve_review(uuid, uuid, jsonb, text)', 'EXECUTE'), false, 'anon cannot execute resolve_review');
SELECT is(has_function_privilege('anon', 'public.rotate_qr(uuid, uuid)', 'EXECUTE'), false, 'anon cannot execute rotate_qr');
SELECT is(has_function_privilege('anon', 'public.save_exception(uuid, jsonb)', 'EXECUTE'), false, 'anon cannot execute save_exception');

-- Employee punch RPCs remain strictly service_role only.
SELECT is(has_function_privilege('anon', 'public.employee_prepare_punch(uuid, text, text, text, text)', 'EXECUTE'), false, 'anon cannot execute employee_prepare_punch');
SELECT is(has_function_privilege('authenticated', 'public.employee_prepare_punch(uuid, text, text, text, text)', 'EXECUTE'), false, 'authenticated cannot execute employee_prepare_punch');
SELECT is(has_function_privilege('anon', 'public.employee_record_punch(uuid, text, text, double precision, double precision, double precision, timestamptz)', 'EXECUTE'), false, 'anon cannot execute employee_record_punch');
SELECT is(has_function_privilege('authenticated', 'public.employee_record_punch(uuid, text, text, double precision, double precision, double precision, timestamptz)', 'EXECUTE'), false, 'authenticated cannot execute employee_record_punch');

-- Manager RPCs remain executable by authenticated (enforced by company ownership inside each RPC).
SELECT is(has_function_privilege('authenticated', 'public.rotate_qr(uuid, uuid)', 'EXECUTE'), true, 'authenticated can execute rotate_qr');
SELECT is(has_function_privilege('authenticated', 'public.save_exception(uuid, jsonb)', 'EXECUTE'), true, 'authenticated can execute save_exception');

SELECT * FROM finish();
ROLLBACK;
