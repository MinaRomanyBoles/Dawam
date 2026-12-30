import 'dart:ui';

import 'package:flutter/material.dart';

import 'aurora_tokens.dart';

class LtrText extends StatelessWidget {
  const LtrText(this.text, {super.key, this.style, this.textAlign});

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(text, style: style, textAlign: textAlign ?? TextAlign.start),
    );
  }
}

class AuroraBackground extends StatelessWidget {
  const AuroraBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const ColoredBox(
          color: AuroraTokens.background,
          child: SizedBox.expand(),
        ),
        PositionedDirectional(
          top: -96,
          end: -40,
          child: _Orb(color: AuroraTokens.orbPeriwinkle.withValues(alpha: 0.7)),
        ),
        PositionedDirectional(
          top: 160,
          start: -96,
          child: _Orb(color: AuroraTokens.orbLavender.withValues(alpha: 0.7)),
        ),
        child,
      ],
    );
  }
}

class _Orb extends StatelessWidget {
  const _Orb({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: 288,
        height: 288,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      ),
    );
  }
}

class AuroraScaffold extends StatelessWidget {
  const AuroraScaffold({
    super.key,
    required this.body,
    this.header,
    this.footer,
    this.bottomNavigationBar,
  });

  final Widget body;
  final Widget? header;
  final Widget? footer;
  final Widget? bottomNavigationBar;

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      backgroundColor: AuroraTokens.background,
      resizeToAvoidBottomInset: true,
      bottomNavigationBar: keyboardOpen ? null : bottomNavigationBar,
      body: AuroraBackground(
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AuroraTokens.pageMargin,
              12,
              AuroraTokens.pageMargin,
              keyboardOpen ? 8 : AuroraTokens.safeBottom,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ?header,
                    Expanded(child: body),
                    if (footer != null)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: (constraints.maxHeight * 0.48).clamp(
                            56.0,
                            constraints.maxHeight,
                          ),
                        ),
                        child: SingleChildScrollView(child: footer),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class AuroraHeader extends StatelessWidget {
  const AuroraHeader({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          if (onBack != null)
            IconButton(
              onPressed: onBack,
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              icon: Icon(
                Directionality.of(context) == TextDirection.rtl
                    ? Icons.arrow_forward
                    : Icons.arrow_back,
              ),
            )
          else
            const SizedBox(width: AuroraTokens.touchMin),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          trailing ?? const SizedBox(width: AuroraTokens.touchMin),
        ],
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AuroraTokens.buttonHeight),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: enabled ? AuroraTokens.actionGradient : null,
          color: enabled ? null : AuroraTokens.primary.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(AuroraTokens.radiusButton),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? onPressed : null,
            borderRadius: BorderRadius.circular(AuroraTokens.radiusButton),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (busy)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  else if (icon != null) ...[
                    Icon(icon, color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AuroraTokens.buttonHeight),
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: icon == null ? const SizedBox.shrink() : Icon(icon),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(AuroraTokens.buttonHeight),
          foregroundColor: AuroraTokens.primary,
          backgroundColor: AuroraTokens.primaryContainer,
          side: BorderSide.none,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AuroraTokens.radiusButton),
          ),
        ),
      ),
    );
  }
}

class AuroraField extends StatelessWidget {
  const AuroraField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.obscure = false,
    this.keyboardType,
    this.ltr = false,
    this.onChanged,
    this.suffix,
    this.errorText,
    this.enabled = true,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final bool obscure;
  final TextInputType? keyboardType;
  final bool ltr;
  final ValueChanged<String>? onChanged;
  final Widget? suffix;
  final String? errorText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: controller,
      enabled: enabled,
      obscureText: obscure,
      keyboardType: keyboardType,
      onChanged: onChanged,
      textDirection: ltr ? TextDirection.ltr : null,
      enableSuggestions: !obscure,
      autocorrect: !obscure,
      decoration: InputDecoration(
        hintText: hint,
        errorText: errorText,
        suffixIcon: suffix,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AuroraTokens.fieldHeight,
          ),
          child: field,
        ),
      ],
    );
  }
}

class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AuroraTokens.radiusLg),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          width: double.infinity,
          padding: padding ?? const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(AuroraTokens.radiusLg),
            border: Border.all(color: Colors.white),
            boxShadow: [
              BoxShadow(
                color: AuroraTokens.shadow.withValues(alpha: 0.1),
                blurRadius: 15,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    required this.background,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}

class SystemStateView extends StatelessWidget {
  const SystemStateView({
    super.key,
    required this.kind,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
  });

  final SystemStateKind kind;
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    if (kind == SystemStateKind.loading) {
      return Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }
    return Center(
      child: SingleChildScrollView(
        child: GlassCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_icon, size: 44, color: _color),
              const SizedBox(height: 16),
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                PrimaryButton(label: actionLabel!, onPressed: onAction),
              ],
            ],
          ),
        ),
      ),
    );
  }

  IconData get _icon => switch (kind) {
    SystemStateKind.empty => Icons.inbox_outlined,
    SystemStateKind.error => Icons.error_outline,
    SystemStateKind.offline => Icons.wifi_off,
    SystemStateKind.unknown => Icons.help_outline,
    SystemStateKind.loading => Icons.hourglass_empty,
  };

  Color get _color => switch (kind) {
    SystemStateKind.empty => AuroraTokens.primary,
    SystemStateKind.error => AuroraTokens.error,
    SystemStateKind.offline => AuroraTokens.warning,
    SystemStateKind.unknown => AuroraTokens.warning,
    SystemStateKind.loading => AuroraTokens.primary,
  };
}

enum SystemStateKind { loading, empty, error, offline, unknown }

class LanguageToggle extends StatelessWidget {
  const LanguageToggle({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.language, size: 18),
      label: Text(label, overflow: TextOverflow.ellipsis),
      style: TextButton.styleFrom(
        minimumSize: const Size(AuroraTokens.touchMin, AuroraTokens.touchMin),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

class ManagerBottomNav extends StatelessWidget {
  const ManagerBottomNav({
    super.key,
    required this.index,
    required this.onSelect,
    required this.labels,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    const icons = [
      Icons.home_outlined,
      Icons.groups_outlined,
      Icons.bar_chart_outlined,
      Icons.more_horiz,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AuroraTokens.navHeight - 16,
          ),
          child: Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onSelect(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          icons[i],
                          color: i == index
                              ? AuroraTokens.primary
                              : AuroraTokens.textSecondary,
                        ),
                        Text(
                          labels[i],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: i == index
                                    ? AuroraTokens.primary
                                    : AuroraTokens.textSecondary,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
