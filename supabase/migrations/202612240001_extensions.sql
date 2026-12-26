-- Extensions and private schema for Dawam local backend.
-- Challenges and rate limits live in private, not among the 26 public tables.

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA extensions;

DO $$
BEGIN
  CREATE EXTENSION IF NOT EXISTS pg_cron;
EXCEPTION
  WHEN OTHERS THEN
    RAISE NOTICE 'pg_cron not available: %', SQLERRM;
END;
$$;

CREATE SCHEMA IF NOT EXISTS private;

REVOKE ALL ON SCHEMA private FROM PUBLIC;
REVOKE ALL ON SCHEMA private FROM anon, authenticated;

GRANT USAGE ON SCHEMA private TO postgres, service_role;
GRANT USAGE ON SCHEMA extensions TO postgres, anon, authenticated, service_role;
