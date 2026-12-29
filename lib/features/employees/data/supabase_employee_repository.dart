import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';

import '../../../core/network/app_failure.dart';
import '../../../core/network/rpc_client.dart';
import '../../../core/network/supabase_gateway.dart';
import '../../../core/time/assignment_dates.dart';
import '../../../core/time/cairo_time.dart';
import '../domain/employee_models.dart';
import '../domain/employee_repository.dart';

class SupabaseEmployeeRepository implements EmployeeRepository {
  SupabaseEmployeeRepository(SupabaseGateway gateway)
    : _rpc = RpcClient(gateway);

  final RpcClient _rpc;
  final Map<String, List<Map<String, dynamic>>> _previews = {};

  @override
  Future<List<EmployeeSummary>> list(
    String companyId, {
    String query = '',
  }) async {
    final employees = await _rpc.select('employees', companyId: companyId);
    final assignments = await _rpc.select('assignments', companyId: companyId);
    final branches = await _rpc.select('branches', companyId: companyId);
    final departments = await _rpc.select('departments', companyId: companyId);
    final needle = query.trim().toLowerCase();
    return employees
        .map((row) => _employee(row, assignments, branches, departments))
        .where((item) {
          if (needle.isEmpty) {
            return true;
          }
          return item.name.toLowerCase().contains(needle) ||
              item.code.toLowerCase().contains(needle);
        })
        .toList();
  }

  @override
  Future<EmployeeSummary> getById(String companyId, String employeeId) async {
    final rows = await list(companyId);
    return rows.firstWhere(
      (item) => item.id == employeeId,
      orElse: () =>
          throw const AppFailure(FailureKind.server, 'Employee not found.'),
    );
  }

  @override
  Future<CreatedEmployee> create({
    required String companyId,
    required String name,
    required String branchId,
    String? departmentId,
    required DateTime hireDate,
  }) async {
    final data = await _rpc.rpc('save_employee', {
      'p_company_id': companyId,
      'p_payload': {
        'name': name,
        'branch_id': branchId,
        'department_id': ?departmentId,
        'start_on': hireDate.toIso8601String().split('T').first,
      },
    });
    final map = _rpc.asMap(data);
    final pin = map['pin']?.toString();
    if (pin == null || pin.isEmpty) {
      throw const AppFailure(FailureKind.server, 'PIN was not returned.');
    }
    final employee = await getById(companyId, map['id'].toString());
    return CreatedEmployee(employee: employee, pinOnce: pin);
  }

  @override
  Future<String> resetPin(String companyId, String employeeId) async {
    final data = await _rpc.rpc('reset_pin', {
      'p_company_id': companyId,
      'p_employee_id': employeeId,
    });
    final pin = _rpc.asMap(data)['pin']?.toString();
    if (pin == null || pin.isEmpty) {
      throw const AppFailure(FailureKind.server, 'PIN was not returned.');
    }
    return pin;
  }

  @override
  Future<ImportPreview> previewImport({
    required String companyId,
    required String fileName,
    required List<int> bytes,
    String? defaultBranchId,
  }) async {
    _previews.removeWhere((key, _) => key.startsWith('$companyId:'));
    final rows = _withDefaultBranch(
      _parseRows(fileName, bytes),
      defaultBranchId,
    );
    final data = await _rpc.rpc('preview_import', {
      'p_company_id': companyId,
      'p_rows': rows,
      'p_default_branch_id': ?defaultBranchId,
    });
    final map = _rpc.asMap(data);
    final previewId = map['preview_key']?.toString() ?? '';
    _previews['$companyId:$previewId'] = rows;
    final errors = _rpc.asList(map['errors']).map((row) {
      return ImportRowError(
        row: (row['row'] as num?)?.toInt() ?? 0,
        message: row['error']?.toString() ?? row['message']?.toString() ?? '',
      );
    }).toList();
    final invalidRows = errors
        .map((item) => item.row)
        .where((row) => row > 0)
        .toSet()
        .length;
    return ImportPreview(
      previewId: previewId,
      fileName: fileName,
      validRows: rows.length - invalidRows,
      errors: errors,
    );
  }

  @override
  Future<List<ImportedEmployee>> commitImport({
    required String companyId,
    required String previewId,
    String? defaultBranchId,
  }) async {
    final key = '$companyId:$previewId';
    final rows = _previews[key];
    if (rows == null) {
      throw const AppFailure(FailureKind.validation, 'Import preview expired.');
    }
    final data = await _rpc.rpc('commit_import', {
      'p_company_id': companyId,
      'p_rows': rows,
      'p_preview_key': previewId,
      'p_default_branch_id': ?defaultBranchId,
    });
    final map = _rpc.asMap(data);
    if (map['ok'] != true) {
      throw const AppFailure(
        FailureKind.validation,
        'Import was not committed.',
      );
    }
    _previews.remove(key);
    return _rpc.asList(map['created']).map((row) {
      return ImportedEmployee(
        id: row['id']?.toString() ?? '',
        code: row['employee_code']?.toString() ?? '',
        name: row['name']?.toString() ?? '',
      );
    }).toList();
  }

  @override
  Future<void> transfer({
    required String companyId,
    required String employeeId,
    required String branchId,
    required DateTime effectiveOn,
  }) async {
    await _rpc.rpc('change_assignment', {
      'p_company_id': companyId,
      'p_employee_id': employeeId,
      'p_to_branch_id': branchId,
      'p_effective_on': effectiveOn.toIso8601String().split('T').first,
      'p_kind': 'transfer',
    });
  }

  @override
  Future<void> terminate(String companyId, String employeeId) async {
    await _rpc.rpc('change_assignment', {
      'p_company_id': companyId,
      'p_employee_id': employeeId,
      'p_to_branch_id': null,
      'p_effective_on': CairoTime.formatDate(DateTime.now().toUtc()),
      'p_kind': 'terminate',
    });
  }

  @override
  Future<void> rehire(
    String companyId,
    String employeeId,
    String branchId,
  ) async {
    await _rpc.rpc('change_assignment', {
      'p_company_id': companyId,
      'p_employee_id': employeeId,
      'p_to_branch_id': branchId,
      'p_effective_on': CairoTime.formatDate(DateTime.now().toUtc()),
      'p_kind': 'rehire',
    });
  }

  EmployeeSummary _employee(
    Map<String, dynamic> row,
    List<Map<String, dynamic>> assignments,
    List<Map<String, dynamic>> branches,
    List<Map<String, dynamic>> departments,
  ) {
    final today = CairoTime.cairoDateOnly(DateTime.now().toUtc());
    Map<String, dynamic>? assignment;
    for (final item in assignments) {
      if (item['employee_id'].toString() == row['id'].toString() &&
          assignmentActiveOn(item['active_dates'], today)) {
        assignment = item;
        break;
      }
    }
    String branchName = '';
    String? branchId;
    String? departmentName;
    if (assignment != null) {
      branchId = assignment['branch_id']?.toString();
      for (final branch in branches) {
        if (branch['id'].toString() == assignment['branch_id'].toString()) {
          branchName = branch['name']?.toString() ?? '';
        }
      }
      if (assignment['department_id'] != null) {
        for (final department in departments) {
          if (department['id'].toString() ==
              assignment['department_id'].toString()) {
            departmentName = department['name']?.toString();
          }
        }
      }
    }
    return EmployeeSummary(
      id: row['id'].toString(),
      code: row['employee_code']?.toString() ?? '',
      name: row['name']?.toString() ?? '',
      branchName: branchName,
      branchId: branchId,
      departmentName: departmentName,
      status: row['archived_at'] == null ? 'active' : 'archived',
    );
  }

  List<Map<String, dynamic>> _parseRows(String fileName, List<int> bytes) {
    if (bytes.isEmpty) {
      throw const AppFailure(
        FailureKind.validation,
        'Selected file is empty.',
        code: 'import_file_invalid',
      );
    }
    final lower = fileName.toLowerCase();
    try {
      if (lower.endsWith('.csv')) {
        var text = utf8.decode(bytes, allowMalformed: true);
        if (text.startsWith('\uFEFF')) {
          text = text.substring(1);
        }
        text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
        final table = const CsvToListConverter(eol: '\n').convert(text);
        if (table.isEmpty) {
          return const [];
        }
        final headers = table.first
            .map((cell) => cell.toString().trim().toLowerCase())
            .toList();
        return table
            .skip(1)
            .where(
              (line) =>
                  line.any((c) => c != null && c.toString().trim().isNotEmpty),
            )
            .map((line) {
              final row = <String, dynamic>{};
              for (var i = 0; i < headers.length && i < line.length; i++) {
                row[headers[i]] = line[i]?.toString().trim();
              }
              return _normalizeImportRow(row);
            })
            .toList();
      }
      final excel = Excel.decodeBytes(Uint8List.fromList(bytes));
      if (excel.tables.isEmpty) {
        return const [];
      }
      final sheet = excel.tables.values.first;
      if (sheet.rows.isEmpty) {
        return const [];
      }
      final headers = sheet.rows.first
          .map((cell) => _excelCellText(cell?.value).toLowerCase())
          .toList();
      return sheet.rows
          .skip(1)
          .where((line) => line.any((c) => _excelCellText(c?.value).isNotEmpty))
          .map((line) {
            final row = <String, dynamic>{};
            for (var i = 0; i < headers.length && i < line.length; i++) {
              row[headers[i]] = _excelCellText(line[i]?.value);
            }
            return _normalizeImportRow(row);
          })
          .toList();
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(
        FailureKind.validation,
        'Could not parse the selected file.',
        code: 'import_file_invalid',
      );
    }
  }

  String _excelCellText(CellValue? value) {
    if (value == null) {
      return '';
    }
    if (value is TextCellValue) {
      return value.value.toString().trim();
    }
    return value.toString().trim();
  }

  Map<String, dynamic> _normalizeImportRow(Map<String, dynamic> row) {
    return {
      'name': row['name'] ?? row['employee_name'] ?? row['الاسم'],
      'employee_code': ?(row['employee_code'] ?? row['code'] ?? row['id']),
      'branch_id': ?row['branch_id'],
      'branch_name': ?(row['branch_name'] ?? row['branch'] ?? row['الفرع']),
      'department_id': ?row['department_id'],
      'department_name':
          ?(row['department_name'] ?? row['department'] ?? row['القسم']),
    };
  }

  List<Map<String, dynamic>> _withDefaultBranch(
    List<Map<String, dynamic>> rows,
    String? defaultBranchId,
  ) {
    if (defaultBranchId == null || defaultBranchId.isEmpty) {
      return rows;
    }
    return rows.map((row) {
      final hasBranch =
          (row['branch_id']?.toString().trim().isNotEmpty ?? false) ||
          (row['branch_name']?.toString().trim().isNotEmpty ?? false);
      if (hasBranch) {
        return row;
      }
      return {...row, 'branch_id': defaultBranchId};
    }).toList();
  }
}
