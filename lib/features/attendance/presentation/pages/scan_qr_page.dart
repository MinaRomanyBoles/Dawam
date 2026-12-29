import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/l10n.dart';
import '../bloc/punch_bloc.dart';

class ScanQrPage extends StatefulWidget {
  const ScanQrPage({super.key});

  @override
  State<ScanQrPage> createState() => _ScanQrPageState();
}

class _ScanQrPageState extends State<ScanQrPage> {
  final _controller = MobileScannerController();
  bool _handled = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _accept(String raw) {
    if (_handled) {
      return;
    }
    final token = _parse(raw);
    if (token == null) {
      setState(() => _error = context.l10n.invalidBranchLink);
      return;
    }
    _handled = true;
    context.read<PunchBloc>().add(PunchQrCaptured(token));
    context.go('/punch');
  }

  String? _parse(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri != null && uri.scheme == 'dawam' && uri.host == 'branch') {
      return uri.queryParameters['token'] ??
          (uri.pathSegments.isEmpty ? null : uri.pathSegments.last);
    }
    if (raw.startsWith('dawam://auth')) {
      return null;
    }
    return raw.trim().isEmpty ? null : raw.trim();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.scanBranchQr,
        onBack: () {
          context.read<PunchBloc>().add(PunchAttemptAbandoned());
          context.go('/');
        },
        trailing: IconButton(
          tooltip: l10n.toggleFlash,
          onPressed: () => _controller.toggleTorch(),
          icon: const Icon(Icons.flash_on),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: MobileScanner(
                controller: _controller,
                onDetect: (capture) {
                  final value = capture.barcodes
                      .map((b) => b.rawValue)
                      .whereType<String>()
                      .firstWhere((v) => v.isNotEmpty, orElse: () => '');
                  if (value.isNotEmpty) {
                    _accept(value);
                  }
                },
                errorBuilder: (context, error) {
                  return Center(child: Text(l10n.cameraDenied));
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  Text(l10n.pointCamera, textAlign: TextAlign.center),
                  Text(l10n.codeDetected, textAlign: TextAlign.center),
                  if (_error != null) Text(_error!),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
