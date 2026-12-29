import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network/app_failure.dart';
import '../../../core/network/fail_closed.dart';
import '../../../core/network/supabase_gateway.dart';
import '../domain/punch_models.dart';
import '../domain/punch_repository.dart';
import 'punch_error_mapper.dart';
import 'punch_receipt_dto.dart';
import 'punch_transport.dart';

class SupabasePunchRepository with FailClosed implements PunchRepository {
  SupabasePunchRepository(this.gateway);

  @override
  final SupabaseGateway gateway;

  @override
  Future<PreparePunchResult> prepare({
    required String requestId,
    required String employeeCode,
    required String pin,
    required PunchAction action,
    String? branchToken,
  }) {
    return closedAsync(() async {
      final data = await _invoke('prepare-punch', {
        'request_id': requestId,
        'employee_code': employeeCode,
        'pin': pin,
        'action': action.wire,
        'branch_token': ?branchToken,
      });
      final receipt = _maybeReceipt(data, employeeCode);
      if (receipt != null) {
        return PreparePunchResult(
          requestId: requestId,
          existingReceipt: receipt,
        );
      }
      if (PunchTransport.isUnknownOutcomeBody(data)) {
        throw const AppFailure(
          FailureKind.unknownOutcome,
          'The server response was not received.',
          code: 'unknown_outcome',
        );
      }
      if (data['ok'] == false) {
        throw AppFailure(
          FailureKind.validation,
          data['error']?.toString() ?? 'Punch was not accepted.',
          code: data['error']?.toString(),
          retryAfterSeconds:
              data['retry_after_s'] as int? ??
              data['retry_after_seconds'] as int?,
        );
      }
      return PreparePunchResult(
        requestId: requestId,
        challenge: data['challenge'] as String?,
        requiresQr: data['requires_qr'] == true,
        requiresLocation: data['requires_location'] == true,
        allowedRadiusM: PunchErrorMapper.parsePositiveRadius(
          data['allowed_radius_m'] ?? data['verification_radius_m'],
        ),
        retryAfterSeconds:
            data['retry_after_s'] as int? ??
            data['retry_after_seconds'] as int?,
      );
    });
  }

  @override
  Future<PunchReceipt> record({
    required String requestId,
    required String challenge,
    String? branchToken,
    LocationReading? location,
  }) {
    return closedAsync(() async {
      final data = await _invoke('record-punch', {
        'request_id': requestId,
        'challenge': challenge,
        'branch_token': ?branchToken,
        if (location != null)
          'location': {
            'lat': location.lat,
            'lng': location.lng,
            'accuracy_m': location.accuracyM,
            'measured_at': location.measuredAt.toIso8601String(),
          },
      });
      if (PunchTransport.isUnknownOutcomeBody(data)) {
        throw const AppFailure(
          FailureKind.unknownOutcome,
          'The server response was not received.',
          code: 'unknown_outcome',
        );
      }
      if (data['accepted'] != true) {
        throw PunchErrorMapper.toFailure(
          PunchErrorMapper.fromFunctionFailure(status: 400, details: data),
        );
      }
      return _receipt(data, data['employee_code']?.toString() ?? '');
    });
  }

  @override
  Future<PunchReceipt?> recover({
    required String requestId,
    required String employeeCode,
    required String pin,
    required PunchAction action,
  }) {
    return closedAsync(() async {
      final data = await _invoke('prepare-punch', {
        'request_id': requestId,
        'employee_code': employeeCode,
        'pin': pin,
        'action': action.wire,
        'recover': true,
      });
      final receipt = _maybeReceipt(data, employeeCode);
      if (receipt != null) {
        return receipt;
      }
      final error = data['error']?.toString();
      if (error == null || error == 'not_found') {
        return null;
      }
      throw AppFailure(
        error == 'request_conflict'
            ? FailureKind.conflict
            : FailureKind.validation,
        error,
        code: error,
      );
    });
  }

  Future<Map<String, dynamic>> _invoke(
    String name,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await gateway.requireClient().functions.invoke(
        name,
        body: body,
      );
      return _map(response.data);
    } on FunctionException catch (error) {
      if (PunchTransport.isUncertain(error)) {
        throw const AppFailure(
          FailureKind.unknownOutcome,
          'The server response was not received.',
          code: 'unknown_outcome',
        );
      }
      final mapped = PunchErrorMapper.fromFunctionFailure(
        status: error.status,
        details: error.details,
      );
      if (PunchTransport.isStructuredPunchBody(error.details)) {
        return {
          'ok': false,
          'accepted': false,
          'error': mapped.code,
          if (mapped.distanceM != null) 'distance_m': mapped.distanceM,
          if (mapped.allowedRadiusM != null)
            'allowed_radius_m': mapped.allowedRadiusM,
        };
      }
      throw const AppFailure(
        FailureKind.unknownOutcome,
        'The server response was not received.',
        code: 'unknown_outcome',
      );
    } catch (error) {
      if (isUncertainTransport(error) || PunchTransport.isUncertain(error)) {
        throw const AppFailure(
          FailureKind.unknownOutcome,
          'The server response was not received.',
          code: 'unknown_outcome',
        );
      }
      rethrow;
    }
  }

  Map<String, dynamic> _map(dynamic data) {
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (data is Map) {
      return data.map((key, value) => MapEntry(key.toString(), value));
    }
    throw const AppFailure(
      FailureKind.unknownOutcome,
      'The server response was not received.',
      code: 'unknown_outcome',
    );
  }

  PunchReceipt? _maybeReceipt(Map<String, dynamic> data, String employeeCode) {
    if (data['receipt'] is Map) {
      final merged = <String, dynamic>{
        ...data,
        ...(data['receipt'] as Map).map(
          (key, value) => MapEntry(key.toString(), value),
        ),
      };
      if (merged['branch_name'] == null && data['branch_name'] != null) {
        merged['branch_name'] = data['branch_name'];
      }
      if (merged['employee_code'] == null && data['employee_code'] != null) {
        merged['employee_code'] = data['employee_code'];
      }
      return _receipt(merged, employeeCode);
    }
    if (data['accepted'] == true && data['punch_id'] != null) {
      return _receipt(data, employeeCode);
    }
    return null;
  }

  PunchReceipt _receipt(Map data, String employeeCode) {
    final dto = PunchReceiptDto.fromJson(
      data.map((key, value) => MapEntry(key.toString(), value)),
    );
    return PunchReceipt(
      requestId: dto.requestId,
      punchId: dto.punchId,
      action: PunchActionWire.parse(dto.action),
      occurredAt: DateTime.parse(dto.occurredAt).toUtc(),
      employeeCode: dto.employeeCode ?? employeeCode,
      branchName: dto.branchName,
    );
  }
}
