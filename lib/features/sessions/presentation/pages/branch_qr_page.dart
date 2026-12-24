import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../../domain/branch_session_repository.dart';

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
  String? _payload;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final repository = context.read<BranchSessionRepository>();
      final session = await repository.load(widget.companyId, widget.branchId);
      var payload = session.qrPayload;
      if (payload == null || payload.isEmpty) {
        payload = await repository.rotateQr(widget.companyId, widget.branchId);
      }
      setState(() => _payload = payload);
    } catch (error) {
      setState(() => _error = error.toString());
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
    final payload = await context.read<BranchSessionRepository>().rotateQr(
      widget.companyId,
      widget.branchId,
    );
    setState(() => _payload = payload);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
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
          : _payload == null || _payload!.isEmpty
          ? SystemStateView(
              kind: SystemStateKind.empty,
              title: l10n.empty,
              body: l10n.qrGenerated,
            )
          : Column(
              children: [
                QrImageView(data: _payload!, size: 220),
                const SizedBox(height: 12),
                LtrText(_payload!),
                Text(l10n.qrGenerated, textAlign: TextAlign.center),
              ],
            ),
      footer: PrimaryButton(label: l10n.replaceQr, onPressed: _rotate),
    );
  }
}
