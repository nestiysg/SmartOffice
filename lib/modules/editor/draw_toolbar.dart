import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../office/drawing.dart';
import '../../office/page_layout.dart' show parseColor;

enum EditorTool { type, pen, marker, eraser, shape, measure }

/// Colours and sizes for each drawing tool, kept while the item is open.
class DrawSettings {
  static const penColors = ['#0f241a', '#1f5fbf', '#d6453d', '#1e8e5a', '#7b4fd6', '#e8792b', '#e64980'];
  static const markerColors = ['#ffd43b', '#8ce99a', '#74c0fc', '#f783ac', '#ffa94d', '#b197fc'];

  // Website widths; highlighter strokes are drawn 2.4× wider, like on the website.
  static const penWidths = [2.0, 4.0, 7.0];
  static const markerWidths = [5.0, 8.0, 12.0];
  static const shapeWidths = [2.0, 3.0, 5.0];
  static const eraserSizes = [8.0, 16.0, 28.0];

  EditorTool tool = EditorTool.type;
  String penColor = penColors.first, markerColor = markerColors.first, shapeColor = '#1f5fbf';
  double penWidth = 2, markerWidth = 8, shapeWidth = 3, eraserSize = 16;
  ShapeKind shape = ShapeKind.rect;
  bool fill = false;

  /// Measure: lengths (drag) or areas (tap the corners).
  bool measureArea = false;

  void select(EditorTool t) => tool = t;

  String get color => switch (tool) {
    EditorTool.marker => markerColor,
    EditorTool.shape => shapeColor,
    _ => penColor,
  };

  double get width => switch (tool) {
    EditorTool.marker => markerWidth,
    EditorTool.shape => shapeWidth,
    EditorTool.eraser => eraserSize,
    _ => penWidth,
  };

  /// A light tint of the shape colour, or none.
  String? get fillValue {
    if (!fill) return null;
    final c = parseColor(shapeColor)!;
    return 'rgba(${(c.r * 255).round()},${(c.g * 255).round()},${(c.b * 255).round()},0.18)';
  }
}

/// Colours, sizes and shapes for the tool that is on, shown above the toolbar.
class DrawOptionsBar extends StatelessWidget {
  const DrawOptionsBar({
    super.key,
    required this.settings,
    required this.onChanged,
    this.scale = 1,
    this.onScale,
    this.areaPoints = 0,
    this.onFinishArea,
  });
  final DrawSettings settings;
  final VoidCallback onChanged;

  /// Measure tool: the drawing scale (1 = actual size, 100 = 1:100).
  final int scale;
  final ValueChanged<int>? onScale;

  /// Corners tapped so far for an area, and finishing it.
  final int areaPoints;
  final VoidCallback? onFinishArea;

  static const _shapeIcons = {
    ShapeKind.rect: Icons.crop_square,
    ShapeKind.ellipse: Icons.circle_outlined,
    ShapeKind.triangle: Icons.change_history,
    ShapeKind.star: Icons.star_border,
    ShapeKind.hexagon: Icons.hexagon_outlined,
    ShapeKind.line: Icons.horizontal_rule,
    ShapeKind.arrow: Icons.arrow_right_alt,
    ShapeKind.darrow: Icons.swap_horiz,
  };

  void _set(VoidCallback f) {
    f();
    onChanged();
  }

  Widget _measureBar() {
    final s = settings;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, icon: Icon(Icons.straighten, size: 18), label: Text('Length')),
                    ButtonSegment(value: true, icon: Icon(Icons.pentagon_outlined, size: 18), label: Text('Area')),
                  ],
                  selected: {s.measureArea},
                  showSelectedIcon: false,
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  onSelectionChanged: (v) => _set(() => s.measureArea = v.first),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<int>(
                tooltip: 'Drawing scale',
                onSelected: onScale,
                itemBuilder: (_) => [for (final k in kScales) PopupMenuItem(value: k, child: Text(k == 1 ? 'Actual size' : '1 : $k'))],
                child: Chip(
                  avatar: const Icon(Icons.aspect_ratio, size: 16),
                  label: Text(scale == 1 ? 'Actual size' : '1 : $scale'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (s.measureArea && areaPoints > 0)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$areaPoints corner${areaPoints == 1 ? '' : 's'}. Tap the first corner or Finish.',
                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(minimumSize: const Size(80, 40)),
                  onPressed: areaPoints >= 3 ? onFinishArea : null,
                  child: const Text('Finish'),
                ),
              ],
            )
          else
            Text(
              s.measureArea ? 'Tap each corner of the area.' : 'Drag from one end to the other.',
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = settings;
    final tool = s.tool;
    if (tool == EditorTool.measure) return _measureBar();
    final colors = tool == EditorTool.marker ? DrawSettings.markerColors : DrawSettings.penColors;
    final widths = switch (tool) {
      EditorTool.marker => DrawSettings.markerWidths,
      EditorTool.shape => DrawSettings.shapeWidths,
      EditorTool.eraser => DrawSettings.eraserSizes,
      _ => DrawSettings.penWidths,
    };
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tool == EditorTool.shape)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final k in ShapeKind.values)
                    _Choice(
                      selected: s.shape == k,
                      onTap: () => _set(() => s.shape = k),
                      child: Icon(_shapeIcons[k], size: 22, color: AppColors.deep),
                    ),
                  Container(width: 1, height: 26, color: AppColors.line, margin: const EdgeInsets.symmetric(horizontal: 4)),
                  Tooltip(
                    message: 'Fill',
                    child: _Choice(
                      selected: s.fill,
                      onTap: () => _set(() => s.fill = !s.fill),
                      child: Icon(s.fill ? Icons.format_color_fill : Icons.format_color_reset_outlined, size: 22, color: AppColors.deep),
                    ),
                  ),
                ],
              ),
            ),
          if (tool == EditorTool.shape) const SizedBox(height: 6),
          Row(
            children: [
              if (tool != EditorTool.eraser)
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final c in colors)
                          _Swatch(
                            color: parseColor(c)!,
                            selected: s.color == c,
                            onTap: () => _set(() {
                              switch (tool) {
                                case EditorTool.marker:
                                  s.markerColor = c;
                                case EditorTool.shape:
                                  s.shapeColor = c;
                                default:
                                  s.penColor = c;
                              }
                            }),
                          ),
                      ],
                    ),
                  ),
                )
              else
                const Expanded(
                  child: Text(
                    'Rub over a drawing to erase it.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ),
              Container(width: 1, height: 26, color: AppColors.line, margin: const EdgeInsets.symmetric(horizontal: 6)),
              for (var i = 0; i < widths.length; i++)
                _Choice(
                  selected: s.width == widths[i],
                  onTap: () => _set(() {
                    switch (tool) {
                      case EditorTool.marker:
                        s.markerWidth = widths[i];
                      case EditorTool.shape:
                        s.shapeWidth = widths[i];
                      case EditorTool.eraser:
                        s.eraserSize = widths[i];
                      default:
                        s.penWidth = widths[i];
                    }
                  }),
                  child: Container(
                    width: 6.0 + i * 6,
                    height: 6.0 + i * 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tool == EditorTool.eraser ? null : parseColor(s.color),
                      border: tool == EditorTool.eraser ? Border.all(color: AppColors.muted, width: 1.5) : null,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          const Text('Two fingers to scroll and zoom', style: TextStyle(color: AppColors.muted, fontSize: 11)),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.selected, required this.onTap});
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: selected ? AppColors.lavender : Colors.transparent, width: 2.5),
        ),
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.black12),
          ),
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.selected, required this.onTap, required this.child});
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        margin: const EdgeInsets.symmetric(horizontal: 1),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: selected ? AppColors.soft : null, borderRadius: BorderRadius.circular(12)),
        child: child,
      ),
    );
  }
}

/// A button in the editor's bottom toolbar.
class ToolButton extends StatelessWidget {
  const ToolButton({super.key, required this.icon, required this.label, required this.onTap, this.selected = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 5),
          decoration: BoxDecoration(color: selected ? AppColors.soft : null, borderRadius: BorderRadius.circular(22)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: selected ? AppColors.deep : AppColors.primaryDeep, size: 22),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, style: heading(11.5, weight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
