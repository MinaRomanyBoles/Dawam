import 'package:json_annotation/json_annotation.dart';

part 'punch_receipt_dto.g.dart';

@JsonSerializable()
class PunchReceiptDto {
  const PunchReceiptDto({
    required this.requestId,
    required this.punchId,
    required this.action,
    required this.occurredAt,
    this.employeeCode,
    this.branchName,
  });

  @JsonKey(name: 'request_id')
  final String requestId;
  @JsonKey(name: 'punch_id')
  final String punchId;
  final String action;
  @JsonKey(name: 'occurred_at')
  final String occurredAt;
  @JsonKey(name: 'employee_code')
  final String? employeeCode;
  @JsonKey(name: 'branch_name')
  final String? branchName;

  factory PunchReceiptDto.fromJson(Map<String, dynamic> json) =>
      _$PunchReceiptDtoFromJson(json);

  Map<String, dynamic> toJson() => _$PunchReceiptDtoToJson(this);
}
