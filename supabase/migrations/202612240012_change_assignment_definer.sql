-- Restore definer rights lost when 007 recreated change_assignment as INVOKER.
-- Managers call this RPC as authenticated and cannot execute private.require_owner.
-- Rollback: ALTER FUNCTION public.change_assignment(...) SECURITY INVOKER;

ALTER FUNCTION public.change_assignment(uuid, uuid, uuid, date, uuid, text) SECURITY DEFINER;
ALTER FUNCTION public.change_assignment(uuid, uuid, uuid, date, uuid, text) SET search_path = '';
REVOKE ALL ON FUNCTION public.change_assignment(uuid, uuid, uuid, date, uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.change_assignment(uuid, uuid, uuid, date, uuid, text) TO authenticated;
