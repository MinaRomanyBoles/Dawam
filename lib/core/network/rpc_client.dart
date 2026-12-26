import 'app_failure.dart';
import 'fail_closed.dart';
import 'supabase_gateway.dart';

class RpcClient with FailClosed {
  RpcClient(this.gateway);

  @override
  final SupabaseGateway gateway;

  Future<dynamic> rpc(String name, [Map<String, dynamic>? params]) {
    return closedAsync(() async {
      return gateway.requireClient().rpc(name, params: params);
    });
  }

  Future<List<Map<String, dynamic>>> select(
    String table, {
    String? companyId,
    String columns = '*',
  }) {
    return selectEq(table, {'company_id': ?companyId}, columns: columns);
  }

  Future<void> probeColumn(String table, String column) {
    return closedAsync(() async {
      await gateway.requireClient().from(table).select(column).limit(1);
    });
  }

  Future<List<Map<String, dynamic>>> selectEq(
    String table,
    Map<String, dynamic> filters, {
    String columns = '*',
  }) {
    return closedAsync(() async {
      var query = gateway.requireClient().from(table).select(columns);
      filters.forEach((key, value) {
        if (value != null) {
          query = query.eq(key, value);
        }
      });
      final rows = await query;
      return (rows as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
    });
  }

  Map<String, dynamic> asMap(dynamic data) {
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (data is Map) {
      return data.map((key, value) => MapEntry(key.toString(), value));
    }
    throw const AppFailure(FailureKind.server, 'Unexpected server payload.');
  }

  List<Map<String, dynamic>> asList(dynamic data) {
    if (data is List) {
      return data.map((row) => asMap(row)).toList();
    }
    if (data is Map && data['rows'] is List) {
      return asList(data['rows']);
    }
    return const [];
  }
}
