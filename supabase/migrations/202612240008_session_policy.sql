-- Allow managers to revise QR/location policy on the current branch session.
CREATE OR REPLACE FUNCTION public.control_session(
  p_company_id uuid,
  p_branch_id uuid,
  p_action text,
  p_until timestamptz DEFAULT NULL,
  p_requires_qr boolean DEFAULT false,
  p_requires_location boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  uid uuid := (SELECT auth.uid());
  sid uuid;
  br public.branches%ROWTYPE;
  until_at timestamptz := coalesce(p_until, 'infinity'::timestamptz);
  next_revision integer;
BEGIN
  IF uid IS NULL OR NOT private.owns_company(p_company_id) THEN
    RAISE EXCEPTION 'not_authorized' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO br FROM public.branches WHERE company_id = p_company_id AND id = p_branch_id;
  IF p_action = 'start' THEN
    UPDATE public.sessions SET state = 'expired', updated_at = now()
    WHERE company_id = p_company_id AND branch_id = p_branch_id AND state = 'active';
    INSERT INTO public.sessions (company_id, branch_id, validity, state)
    VALUES (p_company_id, p_branch_id, tstzrange(now(), until_at, '[)'), 'active')
    RETURNING id INTO sid;
    INSERT INTO public.policy_versions (
      company_id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng
    ) VALUES (
      p_company_id, p_branch_id, sid, 1, p_requires_qr, p_requires_location OR br.location_required, br.latitude, br.longitude
    );
    PERFORM private.resolve_alert(p_company_id, 'session_end:' || p_branch_id::text);
    RETURN jsonb_build_object('session_id', sid, 'state', 'active');
  ELSIF p_action = 'stop' THEN
    UPDATE public.sessions
    SET state = 'stopped', stopped_at = now(), version = version + 1, updated_at = now()
    WHERE company_id = p_company_id AND branch_id = p_branch_id AND state = 'active'
    RETURNING id INTO sid;
    RETURN jsonb_build_object('session_id', sid, 'state', 'stopped');
  ELSIF p_action = 'resume' THEN
    UPDATE public.sessions
    SET state = 'active', stopped_at = NULL, version = version + 1, updated_at = now()
    WHERE company_id = p_company_id AND branch_id = p_branch_id AND state = 'stopped'
    RETURNING id INTO sid;
    RETURN jsonb_build_object('session_id', sid, 'state', 'active');
  ELSIF p_action = 'policy' THEN
    SELECT id INTO sid
    FROM public.sessions
    WHERE company_id = p_company_id
      AND branch_id = p_branch_id
      AND state IN ('active', 'stopped')
    ORDER BY created_at DESC
    LIMIT 1;
    IF sid IS NULL THEN
      RAISE EXCEPTION 'invalid_action';
    END IF;
    IF (p_requires_location OR br.location_required) AND (br.latitude IS NULL OR br.longitude IS NULL) THEN
      RAISE EXCEPTION 'location_required_without_coordinates';
    END IF;
    SELECT coalesce(max(revision), 0) + 1 INTO next_revision
    FROM public.policy_versions
    WHERE company_id = p_company_id AND session_id = sid;
    INSERT INTO public.policy_versions (
      company_id, branch_id, session_id, revision, requires_qr, requires_location, lat, lng
    ) VALUES (
      p_company_id,
      p_branch_id,
      sid,
      next_revision,
      p_requires_qr,
      p_requires_location OR br.location_required,
      br.latitude,
      br.longitude
    );
    RETURN jsonb_build_object('session_id', sid, 'state', 'policy', 'revision', next_revision);
  END IF;
  RAISE EXCEPTION 'invalid_action';
END;
$$;
