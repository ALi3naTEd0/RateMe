import 'package:flutter/material.dart';

/// From this window width on the menu is at the side and the margins are wide.
const double desktopBreakpoint = 600;

/// From this window width on the side menu has room for its labels.
const double fullMenuBreakpoint = 1100;

bool isDesktopLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= desktopBreakpoint;

/// Space between the edge of the page and its content.
double pageGutter(BuildContext context) => isDesktopLayout(context) ? 36 : 20;

/// The large title at the top of each main page, with its actions.
class PageHeader extends StatelessWidget {
  final String title;
  final List<Widget> actions;
  final VoidCallback? onBack;

  const PageHeader({
    super.key,
    required this.title,
    this.actions = const [],
    this.onBack,
  });

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            if (onBack != null)
              Transform.translate(
                offset: const Offset(-12, 0),
                child: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  tooltip: 'Back',
                  onPressed: onBack,
                ),
              ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: onBack == null
                      ? Theme.of(context).textTheme.headlineLarge
                      : Theme.of(context).textTheme.headlineMedium,
                ),
              ),
            ),
            ...actions,
          ],
        ),
      );
}

/// Shows [message] at the bottom of the app.
void showMessage(BuildContext context, String message, {VoidCallback? onUndo}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      persist: false,
      action: onUndo == null
          ? null
          : SnackBarAction(label: 'Undo', onPressed: onUndo),
    ));
}
