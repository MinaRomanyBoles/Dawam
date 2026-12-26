// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'punch_receipt_dto.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PunchReceiptDto _$PunchReceiptDtoFromJson(Map<String, dynamic> json) =>
    PunchReceiptDto(
      requestId: json['request_id'] as String,
      punchId: json['punch_id'] as String,
      action: json['action'] as String,
      occurredAt: json['occurred_at'] as String,
      employeeCode: json['employee_code'] as String?,
      branchName: json['branch_name'] as String?,
    );

Map<String, dynamic> _$PunchReceiptDtoToJson(PunchReceiptDto instance) =>
    <String, dynamic>{
      'request_id': instance.requestId,
      'punch_id': instance.punchId,
      'action': instance.action,
      'occurred_at': instance.occurredAt,
      'employee_code': instance.employeeCode,
      'branch_name': instance.branchName,
    };
