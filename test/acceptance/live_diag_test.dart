import 'package:dawam/features/reviews/data/supabase_review_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'live_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('live diag initialize sign-in and review load', () async {
    if (!liveConfigured()) {
      return;
    }
    final deps = await liveDependencies(
      locationGateway: CountingLocationGateway(insideReading()),
    ).timeout(const Duration(seconds: 15));
    await signInManager(deps).timeout(const Duration(seconds: 15));
    final ids = loadLiveIds();
    final repo = SupabaseReviewRepository(deps.gateway);
    final detail = await repo
        .load(ids['companyId'], ids['reviewHist'])
        .timeout(const Duration(seconds: 15));
    expect(detail.candidateLocalDates.length, greaterThan(1));
  });
}
