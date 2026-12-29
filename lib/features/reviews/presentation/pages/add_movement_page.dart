import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/design/aurora_widgets.dart';
import '../../../../core/l10n/failure_l10n.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/app_failure.dart';
import '../../../../core/time/cairo_time.dart';
import '../../domain/review_repository.dart';
import '../bloc/review_cubit.dart';

class AddMovementPage extends StatefulWidget {
  const AddMovementPage({
    super.key,
    required this.companyId,
    required this.employeeId,
  });

  final String companyId;
  final String employeeId;

  @override
  State<AddMovementPage> createState() => _AddMovementPageState();
}

class _AddMovementPageState extends State<AddMovementPage> {
  final _time = TextEditingController();
  final _reason = TextEditingController();
  String _action = 'IN';
  DateTime _localDate = CairoTime.cairoDateOnly(DateTime.now().toUtc());
  Duration? _offset;
  String? _error;
  bool _busy = false;
  ReviewCubit? _cubit;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cubit ??= ReviewCubit(repository: context.read<ReviewRepository>());
  }

  @override
  void dispose() {
    _cubit?.close();
    _time.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    if (_reason.text.trim().isEmpty || _time.text.trim().isEmpty) {
      setState(() => _error = l10n.requiredField);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _cubit!.addMovement(
        companyId: widget.companyId,
        employeeId: widget.employeeId,
        action: _action,
        localDate: _localDate,
        hm: _time.text.trim(),
        chosenOffset: _offset,
        reason: _reason.text.trim(),
      );
      if (!mounted) return;
      context.go('/manager/${widget.companyId}/employees/${widget.employeeId}');
    } on CairoTimeException catch (error) {
      setState(() {
        _busy = false;
        _error = error.code == 'nonexistent_local_time'
            ? l10n.nonexistentLocalTime
            : error.code == 'repeated_local_time'
            ? l10n.repeatedLocalTime
            : l10n.requiredField;
      });
    } on AppFailure catch (failure) {
      setState(() {
        _busy = false;
        _error = localizeFailure(context, failure);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final repeated = CairoTime.isRepeatedLocal(
      localDate: _localDate,
      hm: _time.text.trim(),
    );
    return AuroraScaffold(
      header: AuroraHeader(
        title: l10n.addMovement,
        onBack: () => context.go(
          '/manager/${widget.companyId}/employees/${widget.employeeId}',
        ),
      ),
      body: ListView(
        children: [
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text(l10n.checkIn),
                selected: _action == 'IN',
                onSelected: (_) => setState(() => _action = 'IN'),
              ),
              ChoiceChip(
                label: Text(l10n.checkOut),
                selected: _action == 'OUT',
                onSelected: (_) => setState(() => _action = 'OUT'),
              ),
            ],
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.correctionDate),
            subtitle: LtrText(CairoTime.formatDate(_localDate.toUtc())),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: DateTime(
                  _localDate.year,
                  _localDate.month,
                  _localDate.day,
                ),
                firstDate: DateTime(_localDate.year - 1),
                lastDate: DateTime(_localDate.year + 1),
              );
              if (picked != null) {
                setState(() {
                  _localDate = DateTime.utc(
                    picked.year,
                    picked.month,
                    picked.day,
                  );
                  _offset = null;
                });
              }
            },
          ),
          AuroraField(
            label: l10n.shiftStart,
            controller: _time,
            ltr: true,
            onChanged: (_) => setState(() => _offset = null),
          ),
          if (repeated) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(l10n.offsetStandard),
                  selected: _offset == CairoTime.standardOffset,
                  onSelected: (_) =>
                      setState(() => _offset = CairoTime.standardOffset),
                ),
                ChoiceChip(
                  label: Text(l10n.offsetDst),
                  selected: _offset == CairoTime.dstOffset,
                  onSelected: (_) =>
                      setState(() => _offset = CairoTime.dstOffset),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          AuroraField(label: l10n.correctionReason, controller: _reason),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
        ],
      ),
      footer: PrimaryButton(
        label: l10n.save,
        busy: _busy,
        onPressed: _busy ? null : _save,
      ),
    );
  }
}
