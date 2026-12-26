-- Device round: later CREATE OR REPLACE restored PUBLIC/anon EXECUTE on manager RPCs.
-- Keep employee punch RPCs service_role only. Do not rewrite earlier migrations.

REVOKE ALL ON FUNCTION public.amend_punch(uuid, uuid, integer, text, timestamptz, boolean, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.amend_punch(uuid, uuid, integer, text, timestamptz, boolean, text) TO authenticated;

REVOKE ALL ON FUNCTION public.check_close(uuid, uuid, date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.check_close(uuid, uuid, date) TO authenticated;

REVOKE ALL ON FUNCTION public.commit_import(uuid, jsonb, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.commit_import(uuid, jsonb, text) TO authenticated;

REVOKE ALL ON FUNCTION public.control_session(uuid, uuid, text, timestamptz, boolean, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.control_session(uuid, uuid, text, timestamptz, boolean, boolean) TO authenticated;

REVOKE ALL ON FUNCTION public.list_alerts(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_alerts(uuid, uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.manual_punch(uuid, uuid, text, timestamptz, text, uuid, uuid, uuid, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.manual_punch(uuid, uuid, text, timestamptz, text, uuid, uuid, uuid, integer) TO authenticated;

REVOKE ALL ON FUNCTION public.preview_import(uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.preview_import(uuid, jsonb) TO authenticated;

REVOKE ALL ON FUNCTION public.read_last_report(uuid, text, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.read_last_report(uuid, text, jsonb) TO authenticated;

REVOKE ALL ON FUNCTION public.reopen_month(uuid, uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reopen_month(uuid, uuid, text) TO authenticated;

REVOKE ALL ON FUNCTION public.resolve_review(uuid, uuid, jsonb, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.resolve_review(uuid, uuid, jsonb, text) TO authenticated;

REVOKE ALL ON FUNCTION public.rotate_qr(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rotate_qr(uuid, uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.save_exception(uuid, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_exception(uuid, jsonb) TO authenticated;
