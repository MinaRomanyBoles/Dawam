BEGIN;
SELECT plan(26);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES
(
  '00000000-0000-0000-0000-000000000000',
  '43aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'audit-manager-a@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{"full_name":"Audit Manager"}', now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  '43aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2',
  'authenticated', 'authenticated', 'audit-manager-b@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{"full_name":"Other Manager"}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name) VALUES
('43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '43aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'Audit Co A'),
('43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2', '43aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', 'Audit Co B');

SELECT set_config('request.jwt.claims', '{"sub":"43aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '43aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);

SAVEPOINT audit_atomicity;
INSERT INTO public.branches (company_id, id, name) VALUES
('43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '43cccccc-cccc-cccc-cccc-ccccccccccc2', 'Rolled Back Branch');
ROLLBACK TO SAVEPOINT audit_atomicity;

-- Exercise the actual manager RPC: explicit append_audit is the only branch
-- audit source after migration 044 removes the duplicate generic trigger.
DO $q$
DECLARE
  branch_id uuid;
BEGIN
  branch_id := (public.manage_organization(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    'branch',
    '{"name":"HQ"}'::jsonb
  )->>'id')::uuid;

  PERFORM public.manage_organization(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    'branch',
    jsonb_build_object('id', branch_id, 'name', 'HQ Updated'),
    1
  );
END;
$q$;

INSERT INTO public.sessions (
  company_id, id, branch_id, validity, state
) VALUES (
  '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '43dddddd-dddd-dddd-dddd-ddddddddddd1',
  (SELECT id FROM public.branches
   WHERE company_id = '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1' AND name = 'HQ Updated'
   LIMIT 1),
  tstzrange('2026-12-30 08:00:00+00'::timestamptz, '2026-12-30 16:00:00+00'::timestamptz, '[)'),
  'active'
);
UPDATE public.sessions
SET state = 'stopped', stopped_at = now(), version = version + 1
WHERE company_id = '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
  AND id = '43dddddd-dddd-dddd-dddd-ddddddddddd1';

-- Prove private.append_audit redacts at storage, not only in the RPC response.
PERFORM private.append_audit(
  '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
  '43aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'privacy_probe',
  'privacy-probe',
  'update',
  NULL,
  '{"name":"safe","latitude":30.1,"longitude":31.2}'::jsonb,
  '{"name":"safe","latitude":30.2,"longitude":31.3}'::jsonb
);

SET LOCAL ROLE authenticated;

DO $q$
DECLARE
  employee_id uuid;
BEGIN
  employee_id := (
    public.save_employee(
      '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
      '{"name":"Ahmed","employee_code":"AUDIT-EMP"}'::jsonb
    )->>'id'
  )::uuid;
  PERFORM public.save_employee(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    jsonb_build_object('id', employee_id, 'name', 'Mohamed'),
    1
  );
END;
$q$;

SELECT is(
  (SELECT count(*)::integer FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    p_entity_key => '43cccccc-cccc-cccc-cccc-ccccccccccc2'
  )),
  0,
  'rolled-back business changes leave no audit event'
);
SELECT is(
  has_table_privilege('authenticated', 'public.audit_events', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'public.audit_events', 'UPDATE')
  AND NOT has_table_privilege('authenticated', 'public.audit_events', 'DELETE'),
  true,
  'authenticated retains RLS-scoped read but cannot mutate the raw audit table'
);
SELECT is(
  has_function_privilege(
    'authenticated',
    'public.list_audit_events(uuid,timestamptz,timestamptz,uuid,text,text,text,text,timestamptz,uuid,integer)',
    'EXECUTE'
  ),
  true,
  'authenticated can call the scoped audit read RPC'
);
SELECT is(
  (SELECT count(*)::integer FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
  )),
  7,
  'company owner sees the expected company audit events'
);
SELECT throws_ok(
  $q$SELECT * FROM public.list_audit_events('43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb2')$q$,
  '42501',
  'not_authorized',
  'cross-company read is rejected'
);
SELECT is(
  (SELECT actor_name FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
  ) LIMIT 1),
  'Audit Manager',
  'actor display name is resolved without exposing email'
);
SELECT is(
  (SELECT count(*)::integer FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', p_entity_type => 'branch'
  )),
  2,
  'entity filter is applied'
);
SELECT is(
  (SELECT count(*)::integer FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', p_search => 'HQ Updated'
  )),
  1,
  'text search matches safe event values'
);
SELECT is(
  (SELECT count(*)::integer FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    p_entity_type => 'branch', p_action => 'create'
  )),
  1,
  'manage_organization branch creation produces exactly one audit event'
);
SELECT is(
  (SELECT count(*)::integer FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    p_entity_type => 'branch', p_action => 'update'
  )),
  1,
  'manage_organization branch update produces exactly one audit event'
);
SELECT is(
  (SELECT old_values->>'name' FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    p_entity_type => 'branch', p_action => 'update'
  ) LIMIT 1),
  'HQ',
  'branch update event contains the previous name'
);
SELECT is(
  (SELECT new_values->>'name' FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    p_entity_type => 'branch', p_action => 'update'
  ) LIMIT 1),
  'HQ Updated',
  'branch update event contains the new name'
);
SELECT is(
  (SELECT count(*)::integer FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    p_entity_type => 'session', p_action => 'update'
  )),
  1,
  'session update is recorded'
);
SELECT is(
  (SELECT old_values ? 'validity' FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    p_entity_type => 'session', p_action => 'update'
  ) LIMIT 1),
  true,
  'session audit includes previous validity'
);
SELECT is(
  (SELECT new_values ? 'validity' FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    p_entity_type => 'session', p_action => 'update'
  ) LIMIT 1),
  true,
  'session audit includes new validity'
);
SELECT is(
  (SELECT count(*)::integer FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    p_actor_id => '43aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1'
  )),
  7,
  'actor filter is applied'
);
SELECT is(
  (SELECT count(*)::integer FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    p_from => now() - interval '1 minute',
    p_to => now() + interval '1 minute'
  )),
  7,
  'date range filter is applied'
);
SELECT is(
  (SELECT old_values->>'name' FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    p_entity_type => 'employee',
    p_action => 'update'
  ) LIMIT 1),
  'Ahmed',
  'employee update event contains previous name'
);
SELECT is(
  (SELECT new_values->>'name' FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    p_entity_type => 'employee',
    p_action => 'update'
  ) LIMIT 1),
  'Mohamed',
  'employee update event contains new name'
);
SELECT is(
  (SELECT (new_values ? 'pin' OR new_values ? 'pin_hash')
   FROM public.list_audit_events(
     '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
     p_entity_type => 'employee',
     p_action => 'update'
   ) LIMIT 1),
  false,
  'employee audit values exclude PIN material'
);
SELECT is(
  (SELECT count(*)::integer FROM public.list_audit_events(
    '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    p_limit => 1
  )),
  1,
  'page size is bounded and applied'
);
SELECT is(
  (SELECT old_values ? 'latitude'
       OR old_values ? 'longitude'
       OR new_values ? 'latitude'
       OR new_values ? 'longitude'
   FROM public.audit_events
   WHERE company_id = '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'
     AND entity_key = 'privacy-probe'),
  false,
  'direct RLS reads receive storage-redacted audit values'
);

RESET ROLE;

SELECT is(
  private.audit_redact_jsonb(
    '{"name":"A","pin":"1234","pin_hash":"hash","qr_token":"secret","latitude":1,"longitude":2,"gps":"raw"}'::jsonb
  ),
  '{"name":"A"}'::jsonb,
  'sensitive fields are removed recursively from audit values'
);
SELECT throws_ok(
  $$UPDATE public.audit_events SET action = 'tampered' WHERE company_id = '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'$$,
  'P0001',
  'audit_events_append_only',
  'audit rows cannot be updated'
);
SELECT throws_ok(
  $$DELETE FROM public.audit_events WHERE company_id = '43bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1'$$,
  'P0001',
  'audit_events_append_only',
  'audit rows cannot be deleted'
);
SELECT throws_ok(
  $$TRUNCATE public.audit_events$$,
  'P0001',
  'audit_events_append_only',
  'audit rows cannot be truncated'
);

SELECT * FROM finish();
ROLLBACK;
