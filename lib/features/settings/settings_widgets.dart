import 'package:flutter/material.dart';

import '../../core/services/logging.dart';
import '../../ui/widgets/page_layout.dart';

/// A page of settings: a title and a column of rows, not too wide.
class SettingsLayout extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const SettingsLayout({
    super.key,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
                pageGutter(context), 28, pageGutter(context), 40),
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageHeader(
                      title: title,
                      onBack: () => Navigator.of(context).maybePop(),
                    ),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class SettingsSection extends StatelessWidget {
  final String title;

  const SettingsSection(this.title, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 28, bottom: 4),
        child: Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
      );
}

class SettingsRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;

  /// Moves [trailing] below the title when there is no room beside it.
  final bool wrap;

  const SettingsRow({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.destructive = false,
    this.wrap = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w500,
                color: destructive ? scheme.error : null)),
        if (subtitle case final text? when text.isNotEmpty)
          Text(text,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant)),
      ],
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            border: Border(bottom: Divider.createBorderSide(context)),
          ),
          child: wrap
              ? Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 8,
                  spacing: 12,
                  children: [label, if (trailing case final widget?) widget])
              : Row(
                  children: [
                    Expanded(
                      child: label,
                    ),
                    if (trailing ??
                            (onTap == null
                                ? null
                                : Icon(Icons.chevron_right,
                                    color: scheme.onSurfaceVariant))
                        case final widget?) ...[
                      const SizedBox(width: 12),
                      widget,
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

/// Runs [task] behind a dialog that cannot be closed, then shows the message
/// it returns, if any.
Future<void> runTask(
    BuildContext context, String label, Future<String?> Function() task) async {
  // The dialog lives above the sections of the app.
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            const SizedBox(width: 20),
            Expanded(child: Text(label)),
          ],
        ),
      ),
    ),
  );

  String? message;
  try {
    message = await task();
  } catch (e, stack) {
    Logging.severe('Error in "$label"', e, stack);
    message = 'Something went wrong. Please try again.';
  }
  navigator.pop();
  if (message != null && context.mounted) showMessage(context, message);
}
