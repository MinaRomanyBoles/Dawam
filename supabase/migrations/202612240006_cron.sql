-- Minute recovery job. Reports are never refreshed automatically.

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.unschedule(jobid)
    FROM cron.job
    WHERE jobname = 'dawam-recover-due-work';

    PERFORM cron.schedule(
      'dawam-recover-due-work',
      '* * * * *',
      $cron$SELECT private.recover_due_work(NULL)$cron$
    );
  ELSE
    RAISE NOTICE 'pg_cron unavailable; recovery remains callable from dashboard reads';
  END IF;
EXCEPTION
  WHEN undefined_table THEN
    RAISE NOTICE 'cron.job unavailable; recovery remains callable from dashboard reads';
  WHEN OTHERS THEN
    RAISE NOTICE 'cron schedule skipped: %', SQLERRM;
END;
$$;

GRANT EXECUTE ON FUNCTION private.recover_due_work(uuid) TO postgres, service_role;
