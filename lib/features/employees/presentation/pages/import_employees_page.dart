import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/company_flow_coordinator.dart';
import '../../../../app/os_sheet_guard.dart';
import '../../../../core/design/aurora_tokens.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../../auth/presentation/bloc/session_bloc.dart';
import '../../../organizations/domain/org_models.dart';
import '../../../organizations/domain/organization_repository.dart';
import '../../domain/employee_models.dart';
import '../../domain/employee_repository.dart';

class ImportEmployeesPage extends StatefulWidget {
  const ImportEmployeesPage({super.key, required this.companyId});
  final String companyId;

  @override
  State<ImportEmployeesPage> createState() => _ImportEmployeesPageState();
}

class _ImportEmployeesPageState extends State<ImportEmployeesPage>
    with WidgetsBindingObserver {
  ImportPreview? _preview;
  String? _selectedFileName;
  String? _error;
  bool _picking = false;
  bool _committing = false;
  int _requestSeq = 0;
  List<BranchSummary> _branches = const [];
  String? _defaultBranchId;
  List<ImportedEmployee> _imported = const [];
  String? _pinOnce;

  bool get _busy => _picking || _committing;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    context
        .read<OrganizationRepository>()
        .listBranches(widget.companyId)
        .then((branches) {
          if (!mounted) {
            return;
          }
          setState(() {
            _branches = branches;
            if (branches.isNotEmpty) {
              _defaultBranchId = branches.first.id;
            }
          });
        })
        .catchError((Object error) {
          if (mounted) {
            setState(() => _error = localizeFailure(context, error));
          }
        });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pinOnce = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _pinOnce != null) {
      setState(() => _pinOnce = null);
    }
  }

  String _errorLabel(String code) {
    final l10n = context.l10n;
    return switch (code) {
      'name_required' => l10n.importErrorNameRequired,
      'duplicate_in_file' => l10n.importErrorDuplicateInFile,
      'employee_code_taken' => l10n.importErrorCodeTaken,
      'branch_required' => l10n.importErrorBranchRequired,
      'department_invalid' => l10n.importErrorDepartmentInvalid,
      'department_mismatch' => l10n.importErrorDepartmentMismatch,
      'active_employee_cap' => l10n.importErrorCap,
      _ => code,
    };
  }

  Future<void> _pick() async {
    if (_busy) return;
    final coordinator = context.read<CompanyFlowCoordinator>();
    final sessionBloc = context.read<SessionBloc>();
    final startedGen = coordinator.generation;
    final seq = ++_requestSeq;

    setState(() {
      _preview = null;
      _selectedFileName = null;
      _error = null;
      _imported = const [];
      _pinOnce = null;
      _picking = true;
    });

    try {
      final outcome = await OsSheetGuard.runWithSession(
        sessionBloc,
        () => FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['csv', 'xlsx', 'xls'],
          withData: true,
        ),
      );
      if (!mounted ||
          seq != _requestSeq ||
          coordinator.acceptIfCurrent(
                companyId: widget.companyId,
                startedGeneration: startedGen,
                value: true,
              ) ==
              null) {
        return;
      }
      if (!outcome.completed) {
        return;
      }
      final result = outcome.value;
      if (result == null || result.files.isEmpty) {
        return;
      }
      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        setState(() {
          _preview = null;
          _selectedFileName = file.name;
          _error = context.l10n.importFileReadError;
        });
        return;
      }
      setState(() {
        _preview = null;
        _selectedFileName = file.name;
        _error = null;
      });
      final preview = await context.read<EmployeeRepository>().previewImport(
        companyId: widget.companyId,
        fileName: file.name,
        bytes: bytes,
        defaultBranchId: _defaultBranchId,
      );
      if (!mounted ||
          seq != _requestSeq ||
          coordinator.acceptIfCurrent(
                companyId: widget.companyId,
                startedGeneration: startedGen,
                value: true,
              ) ==
              null) {
        return;
      }
      setState(() {
        _preview = preview;
        _selectedFileName = preview.fileName;
        _error = null;
      });
    } on AppFailure catch (failure) {
      if (!mounted || seq != _requestSeq) return;
      if (coordinator.acceptIfCurrent(
            companyId: widget.companyId,
            startedGeneration: startedGen,
            value: true,
          ) ==
          null) {
        return;
      }
      setState(() {
        _preview = null;
        _error = failure.code == 'import_file_invalid'
            ? context.l10n.importFileReadError
            : localizeFailure(context, failure);
      });
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      if (coordinator.acceptIfCurrent(
            companyId: widget.companyId,
            startedGeneration: startedGen,
            value: true,
          ) ==
          null) {
        return;
      }
      setState(() {
        _preview = null;
        _error = context.l10n.importPreviewFailed;
      });
    } finally {
      if (mounted && seq == _requestSeq) {
        setState(() => _picking = false);
      }
    }
  }

  Future<void> _commit() async {
    if (_busy) return;
    final preview = _preview;
    if (preview == null || !preview.canCommit) {
      return;
    }
    final coordinator = context.read<CompanyFlowCoordinator>();
    final startedGen = coordinator.generation;
    final seq = _requestSeq;
    setState(() {
      _committing = true;
      _error = null;
    });
    try {
      final created = await context.read<EmployeeRepository>().commitImport(
        companyId: widget.companyId,
        previewId: preview.previewId,
        defaultBranchId: _defaultBranchId,
      );
      if (!mounted ||
          seq != _requestSeq ||
          coordinator.acceptIfCurrent(
                companyId: widget.companyId,
                startedGeneration: startedGen,
                value: true,
              ) ==
              null) {
        return;
      }
      setState(() {
        _imported = created;
        _preview = null;
      });
    } on AppFailure catch (failure) {
      if (!mounted || seq != _requestSeq) return;
      setState(() => _error = localizeFailure(context, failure));
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      setState(() => _error = context.l10n.importCommitFailed);
    } finally {
      if (mounted && seq == _requestSeq) {
        setState(() => _committing = false);
      }
    }
  }

  Future<void> _setupPin(ImportedEmployee employee) async {
    final pin = await context.read<EmployeeRepository>().resetPin(
      widget.companyId,
      employee.id,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _pinOnce = pin;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final preview = _preview;
    final invalidCount = preview == null
        ? 0
        : preview.errors
                  .map((item) => item.row)
                  .where((row) => row > 0)
                  .toSet()
                  .length +
              preview.errors.where((item) => item.row == 0).length;
    final canConfirm = !_busy && preview != null && preview.canCommit;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.importTitle,
        onBack: () => context.go('/manager/${widget.companyId}/employees'),
      ),
      body: ListView(
        children: [
          if (_branches.isNotEmpty)
            DropdownButtonFormField<String>(
              // ignore: deprecated_member_use
              value: _defaultBranchId,
              decoration: InputDecoration(labelText: l10n.importDefaultBranch),
              items: [
                for (final branch in _branches)
                  DropdownMenuItem(value: branch.id, child: Text(branch.name)),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() {
                      _defaultBranchId = value;
                      _preview = null;
                    }),
            ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: l10n.chooseFile,
            busy: _picking,
            onPressed: _busy ? null : _pick,
          ),
          if (_selectedFileName != null) ...[
            const SizedBox(height: 12),
            Text(l10n.selectedFile(_selectedFileName!)),
          ],
          if (preview != null) ...[
            const SizedBox(height: 16),
            Text('${l10n.validRows}: ${preview.validRows}'),
            Text('${l10n.invalidRows}: $invalidCount'),
            Text(l10n.noPartialImport),
            for (final error in preview.errors)
              ListTile(
                title: Text('${l10n.errorsToResolve} ${error.row}'),
                subtitle: Text(_errorLabel(error.message)),
              ),
          ],
          if (_imported.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(l10n.importPinSetupTitle),
            for (final employee in _imported)
              ListTile(
                title: Text(
                  employee.name.isEmpty ? employee.code : employee.name,
                ),
                subtitle: LtrText(employee.code),
                trailing: TextButton(
                  onPressed: () => _setupPin(employee),
                  child: Text(l10n.setupImportedPin),
                ),
              ),
            if (_pinOnce != null) ...[
              Text(l10n.pinShownOnce),
              LtrText(
                _pinOnce!,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              TextButton(
                onPressed: () => setState(() => _pinOnce = null),
                child: Text(l10n.done),
              ),
            ],
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AuroraTokens.error)),
          ],
        ],
      ),
      footer: _imported.isNotEmpty
          ? PrimaryButton(
              label: l10n.done,
              onPressed: () =>
                  context.go('/manager/${widget.companyId}/employees'),
            )
          : PrimaryButton(
              label: preview == null || preview.canCommit
                  ? l10n.confirmImport
                  : l10n.confirmImportBlocked(invalidCount),
              busy: _committing,
              onPressed: canConfirm ? _commit : null,
            ),
    );
  }
}
