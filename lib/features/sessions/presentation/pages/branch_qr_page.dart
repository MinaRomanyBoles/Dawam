import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../domain/branch_session_repository.dart';
import '../bloc/branch_session_cubit.dart';

class BranchQrPage extends StatefulWidget {
  const BranchQrPage({
    super.key,
    required this.companyId,
    required this.branchId,
  });

  final String companyId;
  final String branchId;

  @override
  State<BranchQrPage> createState() => _BranchQrPageState();
}

class _BranchQrPageState extends State<BranchQrPage> {
  BranchSessionCubit? _cubit;
  String? _payload;
  String? _error;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cubit != null) {
      return;
    }
    _cubit = BranchSessionCubit(
      repository: context.read<BranchSessionRepository>(),
      companyId: widget.companyId,
      branchId: widget.branchId,
    );
    _load();
  }

  @override
  void dispose() {
    _cubit?.close();
    super.dispose();
  }

  Future<void> _load() async {
    await _cubit?.load();
    if (!mounted) {
      return;
    }
    setState(() {
      _payload = _cubit?.state.snapshot?.qrPayload ?? _payload;
      _error = _cubit?.state.error == null
          ? null
          : localizeFailure(context, _cubit!.state.error);
    });
  }

  Future<void> _issue() async {
    setState(() => _busy = true);
    try {
      await _cubit!.issueQr();
      setState(() => _payload = _cubit!.state.qrPayload);
      await _load();
    } catch (error) {
      setState(() => _error = localizeFailure(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rotate() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(context.l10n.replaceQrConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.replaceQr),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _cubit!.rotateQr();
    setState(() => _payload = _cubit!.state.qrPayload);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final issued = _cubit?.state.snapshot?.qrIssued == true;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.branchQr,
        onBack: () => context.go(
          '/manager/${widget.companyId}/sessions/${widget.branchId}',
        ),
      ),
      body: _error != null
          ? SystemStateView(
              kind: SystemStateKind.error,
              title: l10n.errorTitle,
              body: _error!,
            )
          : _payload != null && _payload!.isNotEmpty
          ? Column(
              children: [
                QrImageView(data: _payload!, size: 220),
                const SizedBox(height: 12),
                LtrText(_payload!),
                Text(l10n.qrGenerated, textAlign: TextAlign.center),
              ],
            )
          : SystemStateView(
              kind: SystemStateKind.empty,
              title: issued ? l10n.qrAlreadyIssued : l10n.empty,
              body: issued ? l10n.qrSecretHidden : l10n.qrGenerated,
            ),
      footer: issued
          ? PrimaryButton(
              label: l10n.replaceQr,
              busy: _busy,
              onPressed: _rotate,
            )
          : PrimaryButton(label: l10n.createQr, busy: _busy, onPressed: _issue),
    );
  }
}
