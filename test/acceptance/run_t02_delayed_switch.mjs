import { spawnSync } from 'node:child_process';

const flutter = process.env.FLUTTER_BIN || 'C:\\src\\flutter\\bin\\flutter.bat';
const result = spawnSync(
  flutter,
  ['test', 'test/app/company_switch_dashboard_test.dart', 'test/app/company_coordinator_test.dart'],
  { encoding: 'utf8', stdio: 'pipe', shell: process.platform === 'win32' },
);
if (result.status !== 0) {
  throw new Error(result.stderr || result.stdout || 'T02 Flutter coordinator test failed');
}
console.log(
  JSON.stringify({
    flutterCoordinator: true,
    delayedCompanyADiscarded: true,
    currentCompanyBVisible: true,
  }),
);
