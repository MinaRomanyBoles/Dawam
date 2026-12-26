import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../domain/alert_models.dart';
import '../domain/alerts_repository.dart';

class SupabaseAlertsRepository implements AlertsRepository {
  SupabaseAlertsRepository(SupabaseGateway gateway) : _rpc = RpcClient(gateway);

  final RpcClient _rpc;

  @override
  Future<List<AlertItem>> list(String companyId) async {
    final data = await _rpc.rpc('list_alerts', {'p_company_id': companyId});
    final reviews = await _rpc.selectEq('reviews', {
      'company_id': companyId,
      'status': 'open',
    });
    final alerts = _rpc.asList(data).map((row) {
      final source = row['source_key']?.toString() ?? '';
      String? reviewId;
      if (source.startsWith('shift_end:')) {
        final shiftId = source.substring('shift_end:'.length);
        for (final review in reviews) {
          if (review['shift_id']?.toString() == shiftId) {
            reviewId = review['id']?.toString();
            break;
          }
        }
      }
      return AlertItem(
        id: row['id'].toString(),
        title: row['kind']?.toString() ?? '',
        detail: source,
        kind: row['kind']?.toString() ?? '',
        reviewId: reviewId,
      );
    }).toList();
    for (final review in reviews) {
      final id = review['id']?.toString();
      if (id == null || alerts.any((item) => item.reviewId == id)) {
        continue;
      }
      alerts.add(
        AlertItem(
          id: 'review-$id',
          title: review['kind']?.toString() ?? '',
          detail: review['source_key']?.toString() ?? '',
          kind: review['kind']?.toString() ?? '',
          reviewId: id,
        ),
      );
    }
    return alerts;
  }
}
