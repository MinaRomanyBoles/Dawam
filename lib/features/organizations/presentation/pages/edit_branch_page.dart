import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_tokens.dart';
import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../domain/organization_repository.dart';
import '../../domain/radius_validator.dart';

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
  final _radius = TextEditingController(text: '$kDefaultVerificationRadiusM');
  final _dept = TextEditingController();
  final _departments = <String>[];
  int? _loadedVersion;
  bool _busy = false;
  String? _error;
  String? _radiusError;

  @override
  void initState() {
    super.initState();
    _loadBranch();
  }

  @override
  void didUpdateWidget(covariant EditBranchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.companyId != widget.companyId ||
        oldWidget.branchId != widget.branchId) {
      _loadBranch();
    }
  }

  Future<void> _loadBranch({String? preserveBanner}) async {
    if (widget.branchId == 'new') {
      if (mounted) {
        setState(() {
          _name.clear();
          _lat.clear();
          _lng.clear();
          _radius.text = '$kDefaultVerificationRadiusM';
          _departments.clear();
          _loadedVersion = null;
          _error = preserveBanner;
          _radiusError = null;
        });
      }
      return;
    }
    try {
      final branches = await context
          .read<OrganizationRepository>()
          .listBranches(widget.companyId);
      if (!mounted) {
        return;
      }
      for (final branch in branches) {
        if (branch.id == widget.branchId) {
          setState(() {
            _name.text = branch.name;
            _lat.text = branch.latitude?.toString() ?? '';
            _lng.text = branch.longitude?.toString() ?? '';
            _radius.text = '${branch.verificationRadiusM}';
            _loadedVersion = branch.version;
            _departments
              ..clear()
              ..addAll(branch.departments);
            _error = preserveBanner;
            _radiusError = null;
          });
          break;
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _lat.dispose();
    _lng.dispose();
    _radius.dispose();
    _dept.dispose();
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
      await context.read<OrganizationRepository>().saveBranch(
        companyId: widget.companyId,
        branchId: widget.branchId == 'new' ? null : widget.branchId,
        name: _name.text.trim(),
        latitude: double.tryParse(normalizeArabicDigits(_lat.text.trim())),
        longitude: double.tryParse(normalizeArabicDigits(_lng.text.trim())),
        verificationRadiusM: parsedRadius.value!,
        expectedVersion: widget.branchId == 'new' ? null : _loadedVersion,
        departments: _departments,
      );
      if (mounted) {
        context.go('/manager/${widget.companyId}/org');
      }
    } on AppFailure catch (failure) {
      if (!mounted) return;
      if (failure.code == 'version_conflict' ||
          failure.kind == FailureKind.conflict) {
        await _loadBranch(preserveBanner: l10n.branchVersionConflict);
      } else if (failure.code == 'invalid_verification_radius') {
        setState(() => _radiusError = l10n.radiusErrorInvalid);
      } else if (failure.code == 'location_required_without_coordinates') {
        setState(() => _error = l10n.locationConfigInvalid);
      } else {
        setState(() => _error = failure.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.editBranch,
        onBack: () => context.go('/manager/${widget.companyId}/org'),
      ),
      body: ListView(
        children: [
          if (_error != null) ...[
            Text(_error!, style: const TextStyle(color: AuroraTokens.error)),
            const SizedBox(height: 12),
          ],
          AuroraField(label: l10n.branchName, controller: _name),
          const SizedBox(height: 16),
          Text(l10n.manualCoordinates),
          AuroraField(label: l10n.latitude, controller: _lat, ltr: true),
          const SizedBox(height: 12),
          AuroraField(label: l10n.longitude, controller: _lng, ltr: true),
          const SizedBox(height: 16),
          AuroraField(
            label: l10n.verificationRadiusLabel,
            controller: _radius,
            hint: l10n.verificationRadiusHint,
            keyboardType: TextInputType.number,
            ltr: true,
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: _busy
                  ? null
                  : () {
                      setState(() {
                        _radius.text = '$kDefaultVerificationRadiusM';
                        _radiusError = null;
                      });
                    },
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
                  onDeleted: () => setState(() => _departments.remove(dept)),
                ),
            ],
          ),
          AuroraField(label: l10n.addDepartment, controller: _dept),
          TextButton(
            onPressed: () {
              if (_dept.text.trim().isEmpty) return;
              setState(() {
                _departments.add(_dept.text.trim());
                _dept.clear();
              });
            },
            child: Text(l10n.add),
          ),
        ],
      ),
      footer: PrimaryButton(
        label: l10n.saveBranch,
        busy: _busy,
        onPressed: _save,
      ),
    );
  }
}
