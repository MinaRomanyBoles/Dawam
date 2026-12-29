import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_tokens.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/org_models.dart';
import '../../domain/organization_repository.dart';
import '../../domain/radius_validator.dart';
import '../bloc/organization_cubit.dart';

class EditBranchPage extends StatefulWidget {
  const EditBranchPage({
    super.key,
    required this.companyId,
    required this.branchId,
  });

  final String companyId;
  final String branchId;

  @override
  State<EditBranchPage> createState() => _EditBranchPageState();
}

class _EditBranchPageState extends State<EditBranchPage> {
  final _name = TextEditingController();
  final _lat = TextEditingController();
  final _lng = TextEditingController();
  final _radius = TextEditingController();
  final _dept = TextEditingController();
  final _departments = <String>[];
  OrganizationCubit? _cubit;
  int? _loadedVersion;
  bool _loading = false;
  bool _loadFailed = false;
  bool _busy = false;
  int _loadSeq = 0;
  String? _error;
  String? _radiusError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cubit == null) {
      _cubit = OrganizationCubit(
        repository: context.read<OrganizationRepository>(),
        companyId: widget.companyId,
      );
      _loadBranch();
    }
  }

  bool get _isNew => widget.branchId == 'new';

  bool get _canEdit => _isNew
      ? !_busy
      : (!_loading && !_loadFailed && _loadedVersion != null && !_busy);

  @override
  void initState() {
    super.initState();
    _resetForCurrentTarget();
  }

  @override
  void didUpdateWidget(covariant EditBranchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId ||
        oldWidget.branchId != widget.branchId) {
      _cubit?.close();
      _cubit = OrganizationCubit(
        repository: context.read<OrganizationRepository>(),
        companyId: widget.companyId,
      );
      _resetForCurrentTarget();
      _loadBranch();
    }
  }

  void _resetForCurrentTarget() {
    _name.clear();
    _lat.clear();
    _lng.clear();
    _radius.text = _isNew ? '$kDefaultVerificationRadiusM' : '';
    _dept.clear();
    _departments.clear();
    _loadedVersion = null;
    _loading = !_isNew;
    _loadFailed = false;
    _error = null;
    _radiusError = null;
  }

  Future<void> _loadBranch({String? preserveBanner}) async {
    final seq = ++_loadSeq;
    final targetCompanyId = widget.companyId;
    final targetBranchId = widget.branchId;

    if (targetBranchId == 'new') {
      if (mounted) {
        setState(() {
          _resetForCurrentTarget();
          _error = preserveBanner;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _name.clear();
        _lat.clear();
        _lng.clear();
        _radius.clear();
        _dept.clear();
        _departments.clear();
        _loadedVersion = null;
        _loading = true;
        _loadFailed = false;
        _error = preserveBanner;
        _radiusError = null;
      });
    }

    try {
      await _cubit!.loadBranch(targetBranchId);
      final loaded = _cubit!.state;
      if (loaded.error != null) {
        throw loaded.error!;
      }
      final branches = loaded.branches;
      if (!mounted ||
          seq != _loadSeq ||
          widget.companyId != targetCompanyId ||
          widget.branchId != targetBranchId) {
        return;
      }
      BranchSummary? matched;
      for (final branch in branches) {
        if (branch.id == targetBranchId) {
          matched = branch;
          break;
        }
      }
      if (matched == null) {
        setState(() {
          _loading = false;
          _loadFailed = true;
          _loadedVersion = null;
          _error = context.l10n.branchLoadFailed;
        });
        return;
      }
      setState(() {
        _name.text = matched!.name;
        _lat.text = matched.latitude?.toString() ?? '';
        _lng.text = matched.longitude?.toString() ?? '';
        _radius.text = '${matched.verificationRadiusM}';
        _loadedVersion = matched.version;
        _departments
          ..clear()
          ..addAll(matched.departments);
        _loading = false;
        _loadFailed = false;
        _error = preserveBanner;
        _radiusError = null;
      });
    } on AppFailure catch (failure) {
      if (!mounted ||
          seq != _loadSeq ||
          widget.companyId != targetCompanyId ||
          widget.branchId != targetBranchId) {
        return;
      }
      setState(() {
        _loading = false;
        _loadFailed = true;
        _loadedVersion = null;
        _error = failure.code == 'backend_upgrade_required'
            ? context.l10n.backendUpgradeRequired
            : context.l10n.branchLoadFailed;
      });
    } catch (_) {
      if (!mounted ||
          seq != _loadSeq ||
          widget.companyId != targetCompanyId ||
          widget.branchId != targetBranchId) {
        return;
      }
      setState(() {
        _loading = false;
        _loadFailed = true;
        _loadedVersion = null;
        _error = context.l10n.branchLoadFailed;
      });
    }
  }

  @override
  void dispose() {
    _loadSeq++;
    _name.dispose();
    _lat.dispose();
    _lng.dispose();
    _radius.dispose();
    _dept.dispose();
    _cubit?.close();
    super.dispose();
  }

  String _localizedRadiusError(RadiusValidationError error) {
    final l10n = context.l10n;
    switch (error) {
      case RadiusValidationError.blank:
        return l10n.radiusErrorBlank;
      case RadiusValidationError.invalidFormat:
        return l10n.radiusErrorInvalid;
      case RadiusValidationError.nonPositive:
        return l10n.radiusErrorPositive;
      case RadiusValidationError.overflow:
        return l10n.radiusErrorOverflow;
    }
  }

  Future<void> _save() async {
    if (!_canEdit) {
      return;
    }
    if (!_isNew && _loadedVersion == null) {
      return;
    }
    final l10n = context.l10n;
    final parsedRadius = parseVerificationRadius(_radius.text);
    if (!parsedRadius.isValid) {
      setState(() {
        _radiusError = _localizedRadiusError(parsedRadius.error!);
        _error = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _radiusError = null;
    });
    try {
      await _cubit!.saveBranch(
        branchId: _isNew ? null : widget.branchId,
        name: _name.text.trim(),
        latitude: double.tryParse(normalizeArabicDigits(_lat.text.trim())),
        longitude: double.tryParse(normalizeArabicDigits(_lng.text.trim())),
        verificationRadiusM: parsedRadius.value!,
        expectedVersion: _isNew ? null : _loadedVersion,
        departments: _departments,
      );
      if (mounted) {
        context.go('/manager/${widget.companyId}/org');
      }
    } on AppFailure catch (failure) {
      if (!mounted) return;
      if (failure.code == 'backend_upgrade_required') {
        setState(() => _error = l10n.backendUpgradeRequired);
      } else if (failure.code == 'version_conflict' ||
          failure.code == 'version_required' ||
          failure.kind == FailureKind.conflict) {
        await _loadBranch(preserveBanner: l10n.branchVersionConflict);
      } else if (failure.code == 'invalid_verification_radius') {
        setState(() => _radiusError = l10n.radiusErrorInvalid);
      } else if (failure.code == 'location_required_without_coordinates') {
        setState(() => _error = l10n.locationConfigInvalid);
      } else {
        setState(() => _error = localizeFailure(context, failure));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final editable = _canEdit;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.editBranch,
        onBack: () => context.go('/manager/${widget.companyId}/org'),
      ),
      body: ListView(
        children: [
          if (_loading) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 12),
          ],
          if (_error != null) ...[
            Text(_error!, style: const TextStyle(color: AuroraTokens.error)),
            const SizedBox(height: 8),
          ],
          if (_loadFailed) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton(
                onPressed: _loading ? null : () => _loadBranch(),
                child: Text(l10n.retry),
              ),
            ),
            const SizedBox(height: 12),
          ],
          AuroraField(
            label: l10n.branchName,
            controller: _name,
            enabled: editable,
          ),
          const SizedBox(height: 16),
          Text(l10n.manualCoordinates),
          AuroraField(
            label: l10n.latitude,
            controller: _lat,
            ltr: true,
            enabled: editable,
          ),
          const SizedBox(height: 12),
          AuroraField(
            label: l10n.longitude,
            controller: _lng,
            ltr: true,
            enabled: editable,
          ),
          const SizedBox(height: 16),
          AuroraField(
            label: l10n.verificationRadiusLabel,
            controller: _radius,
            hint: l10n.verificationRadiusHint,
            keyboardType: TextInputType.number,
            ltr: true,
            enabled: editable,
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: editable
                  ? () {
                      setState(() {
                        _radius.text = '$kDefaultVerificationRadiusM';
                        _radiusError = null;
                      });
                    }
                  : null,
              child: Text(l10n.resetToDefaultRadius),
            ),
          ),
          if (_radiusError != null)
            Text(
              _radiusError!,
              style: const TextStyle(color: AuroraTokens.error),
            ),
          Text(l10n.manualCoordsHint),
          const SizedBox(height: 16),
          Text('${l10n.departments} (${l10n.optional})'),
          Wrap(
            spacing: 8,
            children: [
              for (final dept in _departments)
                InputChip(
                  label: Text(dept),
                  onDeleted: editable
                      ? () => setState(() => _departments.remove(dept))
                      : null,
                ),
            ],
          ),
          AuroraField(
            label: l10n.addDepartment,
            controller: _dept,
            enabled: editable,
          ),
          TextButton(
            onPressed: editable
                ? () {
                    if (_dept.text.trim().isEmpty) return;
                    setState(() {
                      _departments.add(_dept.text.trim());
                      _dept.clear();
                    });
                  }
                : null,
            child: Text(l10n.add),
          ),
        ],
      ),
      footer: PrimaryButton(
        label: l10n.saveBranch,
        busy: _busy,
        onPressed: editable ? _save : null,
      ),
    );
  }
}
