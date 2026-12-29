# Local Supabase

This project uses the local Supabase CLI (`npx supabase`) with Postgres 17. On this Windows machine Docker runs inside WSL. The Windows `docker` command is not on the default PATH.

## Prerequisites

- Node.js so `npx supabase` can run
- WSL with a running Docker engine and a default `docker0` bridge (`172.17.0.1/16`)
- Flutter dart-defines from an untracked env file. `.env` is not loaded automatically.

If WSL Docker was started with `"bridge":"none"`, restore the default bridge before `npx supabase start`. Host-gateway mapping fails without `docker0`.

Do not put service-role keys in tracked files.

## Start and reset

From WSL, in the repository root:

```bash
npx supabase start
npx supabase test db
```

Do not run `npx supabase db reset` against the working local database. Use that command only on a disposable isolated stack. Apply later files as forward migrations through `202612240041`.

`npx supabase start` prints the local API URL and publishable key. Copy those into untracked `.env`:

```
SUPABASE_URL=http://127.0.0.1:54321
SUPABASE_ANON_KEY=your-local-publishable-key
```

On this Windows + WSL setup the local API listens on `127.0.0.1:54321` only. The emulator alias `http://10.0.2.2:54321` cannot reach that bind. Map the port, then point the emulator build at localhost:

```powershell
adb reverse tcp:54321 tcp:54321
```

Keep `SUPABASE_URL=http://127.0.0.1:54321` in untracked `.env.emulator`.

Run the app with:

```powershell
flutter run --dart-define-from-file=.env
```

On the emulator use `--dart-define-from-file=.env.emulator` after `adb reverse`.

Stop the stack with:

```bash
npx supabase stop
```

## What a disposable reset applies

Use this only on an isolated disposable stack, never on the working local database:

1. Migrations under `supabase/migrations/`
2. Synthetic seed in `supabase/seed.sql` (two managers, companies, branches, hashed PINs)

Email confirmation is enabled locally. Google stays disabled until real provider credentials exist outside git. Auth redirects include `dawam://auth/callback` and `dawam://auth/recovery`. Branch QR uses the separate `dawam://branch` scheme and is not an Auth callback.

## Employee punch functions

`prepare-punch` and `record-punch` are Edge Functions. They do not require a manager JWT. The service role key stays in the local function runtime and is never written into seed, docs, or `.env.example`.

A branch session must be started before a new punch is accepted. Seed branches require a one-off location reading.

## Tests

`npx supabase test db` runs `supabase/tests/*.sql`. Expected public business table count is 26. Challenge and rate-limit tables live in the `private` schema. Apply forward migrations through `202612240041`; do not rewrite published files `001`–`033`. The working database must not be reset to apply them. Cloud Dawam currently remains at `001`–`033` until an authorized later migrate. Local verification uses the same forward sequence.

The real-device acceptance file `integration_test/physical_device_acceptance_test.dart` now skips visibly when fixture dart-defines are missing. T26 is a separate case and skips unless `DAWAM_ACC_REVIEW_ID` is provided. A skipped T26 run is not a two-device pass. Two clients inside one process also do not prove a two-device run.
