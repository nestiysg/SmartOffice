import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app/theme.dart';

// The Glass theme's moving pieces (owner, Dec 2026; the benchmark is My Wallet's
// glass_tab_bar.dart and glass_segmented.dart): a floating frosted tab bar and frosted choice
// bars whose highlight springs to the choice and follows a finger drag.

/// One tab of [GlassTabBar]: its label, key and icon (drawn in the colour given).
class GlassTab {
  const GlassTab({required this.label, required this.icon, this.key});
  final String label;
  final Widget Function(Color color, bool active) icon;
  final Key? key;
}

/// The floating glass tab bar: a frosted pill over the content (which scrolls behind it; use
/// `extendBody`), with a highlight that springs to the chosen tab (420 ms, easeOutBack). Drag
/// along the bar to move the highlight; let go to open that tab.
class GlassTabBar extends StatefulWidget {
  const GlassTabBar({super.key, required this.tabs, required this.selected, required this.onSelect});

  final List<GlassTab> tabs;
  final int selected;
  final ValueChanged<int> onSelect;

  static const height = 64.0;

  /// The room the bar takes at the bottom of the screen (for list padding).
  static double room(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return height + (bottom > 0 ? bottom : 12);
  }

  @override
  State<GlassTabBar> createState() => _GlassTabBarState();
}

class _GlassTabBarState extends State<GlassTabBar> {
  double? _dragX; // while dragging: the highlight's centre in the bar

  int _indexAt(double x, double w) => (x / w).floor().clamp(0, widget.tabs.length - 1);

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.dark;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom > 0 ? bottom : 12),
      child: Container(
        height: GlassTabBar.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.45 : 0.12),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: dark
                      ? [Colors.white.withValues(alpha: 0.16), Colors.white.withValues(alpha: 0.07)]
                      : [Colors.white.withValues(alpha: 0.85), Colors.white.withValues(alpha: 0.62)],
                ),
                border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.18 : 0.9)),
              ),
              child: LayoutBuilder(
                builder: (context, c) {
                  final w = c.maxWidth / widget.tabs.length;
                  final dragging = _dragX != null;
                  final left = dragging ? (_dragX! - w / 2).clamp(0.0, c.maxWidth - w) : widget.selected * w;
                  final active = dragging ? _indexAt(_dragX!, w) : widget.selected;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (d) => setState(() => _dragX = d.localPosition.dx),
                    onHorizontalDragUpdate: (d) => setState(() => _dragX = d.localPosition.dx),
                    onHorizontalDragEnd: (_) {
                      final i = _indexAt(_dragX ?? 0, w);
                      setState(() => _dragX = null);
                      widget.onSelect(i);
                    },
                    onHorizontalDragCancel: () => setState(() => _dragX = null),
                    child: Stack(
                      children: [
                        AnimatedPositioned(
                          duration: dragging ? Duration.zero : const Duration(milliseconds: 420),
                          curve: Curves.easeOutBack,
                          left: left + 4,
                          width: w - 8,
                          top: 4,
                          bottom: 4,
                          child: AnimatedScale(
                            duration: const Duration(milliseconds: 200),
                            scale: dragging ? 1.06 : 1,
                            child: DecoratedBox(
                              key: const Key('glass-tab-highlight'),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(28),
                                color: dark ? Colors.black.withValues(alpha: 0.38) : AppColors.primary.withValues(alpha: 0.16),
                                border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.06 : 0.7)),
                              ),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < widget.tabs.length; i++)
                              Expanded(
                                child: _TabItem(key: widget.tabs[i].key, tab: widget.tabs[i], active: i == active, onTap: () => widget.onSelect(i)),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({super.key, required this.tab, required this.active, required this.onTap});
  final GlassTab tab;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? (AppColors.dark ? Colors.white : const Color(0xFF166534)) : AppColors.muted;
    return Semantics(
      button: true,
      selected: active,
      label: tab.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(duration: const Duration(milliseconds: 250), curve: Curves.easeOutBack, scale: active ? 1.12 : 1, child: tab.icon(color, active)),
            const SizedBox(height: 4),
            Text(
              tab.label,
              maxLines: 1,
              style: TextStyle(fontSize: 11, fontWeight: active ? FontWeight.w700 : FontWeight.w600, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// A frosted glass choice bar: the glossy green highlight springs to the chosen option and
/// follows a drag along the bar; let go to choose there.
class GlassSegmented extends StatefulWidget {
  const GlassSegmented({super.key, required this.labels, required this.selected, required this.onSelect, this.height = 38, this.keys});

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  final double height;

  /// Optional keys for the options (tests).
  final List<Key>? keys;

  @override
  State<GlassSegmented> createState() => _GlassSegmentedState();
}

class _GlassSegmentedState extends State<GlassSegmented> {
  double? _dragX;

  int _indexAt(double x, double w) => (x / w).floor().clamp(0, widget.labels.length - 1);

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.dark;
    const radius = 16.0;
    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(color: dark ? const Color(0xFF3B423E) : Colors.white, spreadRadius: 1),
          if (!dark) BoxShadow(color: const Color(0xFF1E5032).withValues(alpha: 0.07), blurRadius: 18, offset: const Offset(0, 6)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: dark
                    ? [const Color(0xFF2D332F).withValues(alpha: 0.94), const Color(0xFF252B28).withValues(alpha: 0.94)]
                    : [Colors.white.withValues(alpha: 0.9), Colors.white.withValues(alpha: 0.65)],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: LayoutBuilder(
                builder: (context, c) {
                  final w = c.maxWidth / widget.labels.length;
                  final dragging = _dragX != null;
                  final left = dragging ? (_dragX! - w / 2).clamp(0.0, c.maxWidth - w) : widget.selected * w;
                  final active = dragging ? _indexAt(_dragX!, w) : widget.selected;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) => widget.onSelect(_indexAt(d.localPosition.dx, w)),
                    onHorizontalDragStart: (d) => setState(() => _dragX = d.localPosition.dx),
                    onHorizontalDragUpdate: (d) => setState(() => _dragX = d.localPosition.dx),
                    onHorizontalDragEnd: (_) {
                      final i = _indexAt(_dragX ?? 0, w);
                      setState(() => _dragX = null);
                      if (i != widget.selected) widget.onSelect(i);
                    },
                    onHorizontalDragCancel: () => setState(() => _dragX = null),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        AnimatedPositioned(
                          duration: dragging ? Duration.zero : const Duration(milliseconds: 420),
                          curve: Curves.easeOutBack,
                          left: left,
                          width: w,
                          top: 0,
                          bottom: 0,
                          child: AnimatedScale(
                            duration: const Duration(milliseconds: 200),
                            scale: dragging ? 1.05 : 1,
                            child: DecoratedBox(
                              key: const Key('glass-segment-highlight'),
                              decoration: BoxDecoration(gradient: Glass.gloss, borderRadius: BorderRadius.circular(radius - 4), boxShadow: Glass.glow),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < widget.labels.length; i++)
                              Expanded(
                                child: Semantics(
                                  key: widget.keys?[i],
                                  button: true,
                                  selected: i == active,
                                  child: Center(
                                    child: AnimatedDefaultTextStyle(
                                      duration: const Duration(milliseconds: 200),
                                      style: TextStyle(
                                        fontFamily: kUiFont,
                                        fontSize: 12.5,
                                        fontWeight: i == active ? FontWeight.w800 : FontWeight.w600,
                                        color: i == active ? Colors.white : AppColors.muted,
                                      ),
                                      child: Text(widget.labels[i], maxLines: 1),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A 6 px glass progress bar: a soft track and a fill fading in from [color].
class GlassProgress extends StatelessWidget {
  const GlassProgress({super.key, required this.value, this.color, this.height = 6});
  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Glass.green;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: Glass.track)),
            FractionallySizedBox(
              widthFactor: value.clamp(0, 1).toDouble(),
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [c.withValues(alpha: 0.6), c]),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
