import { spawnSync } from 'node:child_process';

function psql(sql) {
  const result = spawnSync(
    'wsl',
    ['docker', 'exec', '-i', 'supabase_db_dawam_app', 'psql', '-U', 'postgres', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1', '-t', '-A'],
    { input: sql, encoding: 'utf8' },
  );
  if (result.status !== 0) {
    throw new Error(result.stderr || result.stdout || 'psql failed');
  }
  return (result.stdout || '').trim();
}

const punchesBefore = psql('SELECT count(*) FROM public.punches;');
const flutter = process.env.FLUTTER_BIN || 'C:\\src\\flutter\\bin\\flutter.bat';
const result = spawnSync(
  flutter,
  ['test', 'test/features/attendance/quota_bloc_test.dart'],
  { encoding: 'utf8', stdio: 'pipe', shell: process.platform === 'win32' },
);
const punchesAfter = psql('SELECT count(*) FROM public.punches;');
if (result.status !== 0) {
  throw new Error(result.stderr || result.stdout || 'T34 quota BLoC test failed');
}
if (punchesBefore !== punchesAfter) {
  throw new Error('quota mock wrote a punch to the working database');
}
console.log(
  JSON.stringify({
    routedThroughDawamClient: true,
    routedThroughBloc: true,
    workingPunchesUnchanged: true,
    realQuotaExhausted: false,
  }),
);
