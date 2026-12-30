BEGIN;
SELECT plan(6);

INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) VALUES (
  '00000000-0000-0000-0000-000000000000',
  '38aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1',
  'authenticated', 'authenticated', 'audit-phase3@example.test',
  extensions.crypt('local-pass', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}', '{}', now(), now()
);

INSERT INTO public.companies (id, owner_id, name) VALUES
('38bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '38aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', 'Phase3 Co');

INSERT INTO public.branches (company_id, id, name, latitude, longitude, location_required) VALUES
('38bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1', '38cccccc-cccc-cccc-cccc-ccccccccccc1', 'HQ', 30.0444, 31.2357, false);

SELECT is(
  has_function_privilege('anon', 'public.preview_import(uuid, jsonb, uuid)', 'EXECUTE'),
  false,
  'anon cannot preview import'
);
SELECT is(
  has_function_privilege('authenticated', 'public.commit_import(uuid, jsonb, text, uuid)', 'EXECUTE'),
  true,
  'authenticated can commit import with a default branch'
);

SELECT set_config('request.jwt.claims', '{"sub":"38aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1","role":"authenticated"}', true);
SELECT set_config('request.jwt.claim.sub', '38aaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', true);
SET LOCAL ROLE authenticated;

SELECT is(
  (public.preview_import(
    '38bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    '[{"name":"Default Branch","employee_code":"889555"}]'::jsonb,
    '38cccccc-cccc-cccc-cccc-ccccccccccc1'
  )->>'ok')::boolean,
  true,
  'preview accepts a missing row branch when a company default is supplied'
);
SELECT is(
  (public.preview_import(
    '38bbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbb1',
    '[{"name":"No Branch","employee_code":"889556"}]'::jsonb,
    NULL
  )->>'ok')::boolean,
  false,
  'preview still rejects a missing branch without a default'
);

RESET ROLE;
SELECT ok(
  pg_get_functiondef('public.list_alert_details(uuid, uuid)'::regprocedure)
    LIKE '%employee_name%',
  'alert details include employee labels'
);
SELECT is(
  has_function_privilege('anon', 'public.list_alert_details(uuid, uuid)', 'EXECUTE'),
  false,
  'anon cannot list labeled alerts'
);

SELECT * FROM finish();
ROLLBACK;
