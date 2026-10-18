import 'package:flutter/material.dart';

import '../app/theme.dart';

/// The buttons at the bottom of a form (Back / Next, Send). Put it at the end of the
/// body, not in `bottomNavigationBar`, so it stays above the keyboard. While the
/// keyboard is open it becomes a slim bar with "Done" (hides the keyboard) and the
/// main button.
class BottomActions extends StatefulWidget {
  const BottomActions({super.key, required this.primary, this.secondary});

  /// The main button (Next, Send…).
  final Widget primary;

  /// Shown next to it when the keyboard is closed (Back).
  final Widget? secondary;

  @override
  State<BottomActions> createState() => _BottomActionsState();
}

class _BottomActionsState extends State<BottomActions> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // the keyboard opened or closed
  @override
  void didChangeMetrics() => setState(() {});

  @override
  Widget build(BuildContext context) {
    // Inside a Scaffold body MediaQuery no longer has the keyboard, so ask the view.
    final keyboard = View.of(context).viewInsets.bottom > 0;
    final primary = widget.primary, secondary = widget.secondary;
    if (keyboard) {
      final theme = Theme.of(context);
      final compact = WidgetStatePropertyAll(const Size.fromHeight(44));
      return DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.sheet,
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
          child: Row(
            children: [
              TextButton.icon(
                key: const ValueKey('keyboard-done'),
                onPressed: () => FocusManager.instance.primaryFocus?.unfocus(),
                icon: const Icon(Icons.keyboard_hide_outlined),
                label: const Text('Done'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Theme(
                  data: theme.copyWith(
                    filledButtonTheme: FilledButtonThemeData(style: theme.filledButtonTheme.style?.copyWith(minimumSize: compact)),
                    outlinedButtonTheme: OutlinedButtonThemeData(style: theme.outlinedButtonTheme.style?.copyWith(minimumSize: compact)),
                  ),
                  child: primary,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ColoredBox(
      color: AppColors.skyBottom,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Row(
            children: [
              if (secondary != null) ...[Expanded(child: secondary), const SizedBox(width: 12)],
              Expanded(flex: 2, child: primary),
            ],
          ),
        ),
      ),
    );
  }
}
