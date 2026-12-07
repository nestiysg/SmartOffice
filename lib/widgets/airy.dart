import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../app/theme.dart';
import '../models/user.dart';
import '../office/office_doc.dart';
import '../office/page_layout.dart';
import '../office/page_painter.dart';
import '../office/photo_cache.dart';
import '../modules/home/new_sheet.dart' show NewOfficeButton;
import 'fairy.dart';

// The building blocks of the home-style screens: big rounded cards, pill chips with
// 3D icons, picture tiles in side-scrolling rows and the tear-off calendar.

/// The 3D-style icon for an item kind (assets/icons/).
class KindArt extends StatelessWidget {
  const KindArt(this.kind, {super.key, this.size = 30});
  final ItemKind kind;
  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/icons/${kind.id}.svg', width: size, height: size);
}

/// A pill-shaped filter chip with a picture.
class PillChip extends StatelessWidget {
  const PillChip({super.key, required this.label, required this.icon, this.selected = false, this.onTap});
  final String label;
  final Widget icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      decoration: selected ? BoxDecoration(gradient: Glass.gloss, borderRadius: BorderRadius.circular(23), boxShadow: Glass.glow) : Glass.card(radius: 23),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(23),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 16, 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(width: 30, height: 30, child: icon),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(fontWeight: selected ? FontWeight.w800 : FontWeight.w600, fontSize: 15, color: selected ? Colors.white : AppColors.deep),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The kinds in chip order.
const kChipKinds = [ItemKind.note, ItemKind.minutes, ItemKind.design, ItemKind.calendar];

/// The row of kind chips (All, Notes, Minutes, Designs, Calendars). [selected] null = All.
class KindChips extends StatelessWidget {
  const KindChips({super.key, required this.selected, required this.onChanged, this.kinds = kChipKinds});
  final ItemKind? selected;
  final ValueChanged<ItemKind?> onChanged;
  final List<ItemKind> kinds;

  static String chipLabel(ItemKind k) => switch (k) {
    ItemKind.note => 'Notes',
    ItemKind.design => 'Designs',
    ItemKind.minutes => 'Minutes',
    ItemKind.calendar => 'Calendar',
  };

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 62,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
        children: [
          PillChip(
            key: const ValueKey('chip-all'),
            label: 'All',
            icon: Image.asset('assets/nestiy/front.webp'),
            selected: selected == null,
            onTap: () => onChanged(null),
          ),
          for (final k in kinds) ...[
            const SizedBox(width: 10),
            PillChip(key: ValueKey('chip-${k.id}'), label: chipLabel(k), icon: KindArt(k), selected: selected == k, onTap: () => onChanged(k)),
          ],
        ],
      ),
    );
  }
}

/// The tear-off calendar picture: "IN 2 DAYS", "TODAY 18 OCT".
class TearCalendar extends StatelessWidget {
  const TearCalendar({super.key, required this.top, required this.big, required this.bottom, this.size = 92});
  final String top, big, bottom;
  final double size;

  @override
  Widget build(BuildContext context) {
    final s = size / 92;
    Widget ring(double left) => Positioned(
      left: left * s,
      top: 0,
      child: Container(
        width: 8 * s,
        height: 22 * s,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4 * s),
          gradient: const LinearGradient(colors: [Color(0xFF8A90A8), Color(0xFFE4E6EE), Color(0xFF8A90A8)]),
        ),
      ),
    );
    return SizedBox(
      width: size,
      height: size * 1.04,
      child: Stack(
        children: [
          Positioned.fill(
            top: 8 * s,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18 * s),
                gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF70B275), Color(0xFF2E7D32)]),
                boxShadow: [BoxShadow(color: const Color(0xFF2E7D32).withValues(alpha: 0.30), blurRadius: 12 * s, offset: Offset(0, 6 * s))],
              ),
            ),
          ),
          Positioned.fill(
            left: 7 * s,
            right: 7 * s,
            top: 15 * s,
            bottom: 7 * s,
            child: ClipPath(
              clipper: _CurlClipper(),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12 * s),
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Color(0xFFF4F3F8)]),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      top,
                      style: TextStyle(fontSize: 9 * s, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: const Color(0xFF5C607A)),
                    ),
                    Text(
                      big,
                      style: TextStyle(fontFamily: kHeadingFont, fontSize: 34 * s, height: 1, fontWeight: FontWeight.w900, color: const Color(0xFF2E7D32)),
                    ),
                    Text(
                      bottom,
                      style: TextStyle(fontSize: 9 * s, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: const Color(0xFF5C607A)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: 7 * s,
            bottom: 7 * s,
            child: CustomPaint(size: Size(22 * s, 24 * s), painter: _CurlPainter()),
          ),
          ring(26),
          ring(58),
        ],
      ),
    );
  }

  /// "IN 2 DAYS", "TODAY 18 OCT" or "TOMORROW 19 OCT" for [day] counted from [today].
  factory TearCalendar.until(DateTime day, DateTime today, {Key? key, double size = 92}) {
    final d = DateTime(day.year, day.month, day.day).difference(DateTime(today.year, today.month, today.day)).inDays;
    const months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    if (d <= 1) return TearCalendar(key: key, size: size, top: d <= 0 ? 'TODAY' : 'TOMORROW', big: '${day.day}', bottom: months[day.month - 1]);
    return TearCalendar(key: key, size: size, top: 'IN', big: '$d', bottom: 'DAYS');
  }
}

class _CurlClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..moveTo(0, 0)
    ..lineTo(s.width, 0)
    ..lineTo(s.width, s.height * 0.72)
    ..lineTo(s.width * 0.76, s.height)
    ..lineTo(0, s.height)
    ..close();

  @override
  bool shouldReclip(_CurlClipper old) => false;
}

class _CurlPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawPath(
      Path()
        ..moveTo(0, s.height)
        ..lineTo(s.width, 0)
        ..lineTo(0, 0)
        ..close(),
      Paint()..color = const Color(0xFFE3E1EC),
    );
  }

  @override
  bool shouldRepaint(_CurlPainter old) => false;
}

/// A white circle button (back, share, more, the "see all" arrow).
class RoundButton extends StatelessWidget {
  const RoundButton({super.key, required this.icon, this.onTap, this.tooltip, this.flat = false, this.size = 42});
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;

  /// Grey without a shadow (the "see all" arrow next to a section title).
  final bool flat;
  final double size;

  @override
  Widget build(BuildContext context) {
    final b = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: flat ? AppColors.soft : AppColors.card, shape: BoxShape.circle, boxShadow: flat ? null : cardShadow()),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Icon(icon, size: size * 0.48, color: AppColors.deep),
        ),
      ),
    );
    return tooltip == null ? b : Tooltip(message: tooltip!, child: b);
  }
}

/// A bold section title with a round arrow to see everything.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.onMore, this.padding = const EdgeInsets.fromLTRB(22, 28, 18, 14)});
  final String title;
  final VoidCallback? onMore;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(child: Text(title, style: heading(23))),
          if (onMore != null) RoundButton(icon: Icons.arrow_forward_rounded, flat: true, size: 38, onTap: onMore, tooltip: 'See all'),
        ],
      ),
    );
  }
}

/// The big card at the top: a title, a line under it and a picture on the right.
class FeatureCard extends StatelessWidget {
  const FeatureCard({super.key, required this.title, this.subtitle, required this.art, this.onTap, this.margin = const EdgeInsets.fromLTRB(18, 10, 18, 0)});
  final String title;
  final InlineSpan? subtitle;
  final Widget art;
  final VoidCallback? onTap;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: GlassCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(22, 18, 18, 18),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: heading(19.5), maxLines: 3, overflow: TextOverflow.ellipsis),
                  if (subtitle != null) ...[
                    const SizedBox(height: 8),
                    Text.rich(
                      subtitle!,
                      style: TextStyle(fontSize: 14, color: AppColors.muted, height: 1.35),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            art,
          ],
        ),
      ),
    );
  }
}

/// A side-scrolling row of tiles.
class TileRow extends StatelessWidget {
  const TileRow({super.key, required this.children, this.height = 216});
  final List<Widget> children;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: children.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (_, i) => children[i],
      ),
    );
  }
}

/// A square picture with a title and a line under it (an Office, a note, a meeting).
class CoverTile extends StatelessWidget {
  const CoverTile({super.key, required this.cover, required this.title, this.subtitle = '', this.badge, this.menu, this.onTap, this.size = 148});
  final Widget cover;
  final String title, subtitle;

  /// A small white label on the picture ("Edited today").
  final String? badge;

  /// A button on the picture's top right (for example the item's menu).
  final Widget? menu;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.shadow.withValues(alpha: AppColors.dark ? 0.35 : 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  cover,
                  if (badge != null)
                    Positioned(
                      left: 10,
                      top: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.95),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))],
                        ),
                        child: Text(
                          badge!,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF222634)),
                        ),
                      ),
                    ),
                  if (menu != null) Positioned(right: 4, top: 4, child: menu!),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.deep),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Soft pastel backgrounds for picture tiles.
const kPastels = [
  [Color(0xFFE8F5E9), Color(0xFFDCEFDD)],
  [Color(0xFFE0F2F1), Color(0xFFE8F5E9)],
  [Color(0xFFF1F8E9), Color(0xFFFFF8E1)],
  [Color(0xFFE3F2FD), Color(0xFFE8F5E9)],
  [Color(0xFFFFF3E0), Color(0xFFF1F8E9)],
  [Color(0xFFECEFF1), Color(0xFFE8F5E9)],
];

/// A stable small number for [key], to pick a colour or a pose.
int pickFor(String key, int n) => key.codeUnits.fold<int>(7, (a, c) => (a * 31 + c) & 0x7fffffff) % n;

/// A pastel picture with Nestiy in it.
class NestiyCover extends StatelessWidget {
  const NestiyCover({super.key, required this.seed, this.pose, this.art});
  final String seed;
  final NestiyPose? pose;

  /// Shown small in the corner (the item kind).
  final Widget? art;

  static const _poses = [NestiyPose.hello, NestiyPose.working, NestiyPose.idea, NestiyPose.celebrate, NestiyPose.wink, NestiyPose.thinking];

  @override
  Widget build(BuildContext context) {
    final colors = kPastels[pickFor(seed, kPastels.length)];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
      ),
      child: LayoutBuilder(
        builder: (_, c) => Stack(
          children: [
            Positioned(
              left: c.maxWidth * 0.13,
              right: c.maxWidth * 0.13,
              bottom: c.maxHeight * 0.05,
              child: Image.asset('assets/nestiy/${(pose ?? _poses[pickFor(seed, _poses.length)]).name}.webp', fit: BoxFit.contain),
            ),
            if (art != null) Positioned(left: 10, bottom: 10, child: art!),
          ],
        ),
      ),
    );
  }
}

/// The top of an item's first page, as a picture.
class PagePreview extends StatelessWidget {
  const PagePreview({super.key, required this.item});
  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final pages = itemPages(item);
    final kind = strOf(item['kind']);
    return ColoredBox(
      color: Colors.white,
      child: pages.isEmpty
          ? const SizedBox.expand()
          : ClipRect(
              child: LayoutBuilder(
                builder: (_, c) {
                  // the top left of the paper, close up, like a photo of it
                  final w = c.maxWidth / 0.62;
                  return OverflowBox(
                    alignment: Alignment.topLeft,
                    maxWidth: w,
                    maxHeight: w * kPageH / kPageW,
                    child: Transform.translate(
                      offset: Offset(-w * 0.05, -w * 0.035),
                      child: CustomPaint(
                        size: Size(w, w * kPageH / kPageW),
                        painter: PagePainter(kind: kind, page: pages.first, images: PhotoCache.instance.images),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// A wide card with a title, a button and Nestiy (for example "Ask Nestiy for next steps").
class PromoCard extends StatelessWidget {
  const PromoCard({super.key, required this.title, required this.action, required this.pose, this.onTap, this.width = 330});
  final String title, action;
  final NestiyPose pose;
  final VoidCallback? onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: GlassCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: heading(19), maxLines: 3, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(22)),
                    child: Text(
                      action,
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.deep),
                    ),
                  ),
                ],
              ),
            ),
            Nestiy(pose, size: 108),
          ],
        ),
      ),
    );
  }
}

/// The big white search pill at the top of the home screen.
class SearchPill extends StatelessWidget {
  const SearchPill({super.key, required this.hint, this.onTap});
  final String hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
      child: GlassCard(
        key: const ValueKey('search'),
        radius: 30,
        onTap: onTap,
        padding: const EdgeInsets.symmetric(vertical: 19),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_rounded, size: 24, color: AppColors.deep),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                hint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.deep),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A grid of tiles (when a chip or "see all" picks one kind).
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.builder, required this.count});
  final Widget Function(double size, int i) builder;
  final int count;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, c) {
        final cols = c.maxWidth > 700 ? 4 : 2;
        final size = (c.maxWidth - 40 - 14.0 * (cols - 1)) / cols;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Wrap(spacing: 14, runSpacing: 20, children: [for (var i = 0; i < count; i++) builder(size, i)]),
        );
      },
    );
  }
}

/// The picture for an item: the top of its first page, or Nestiy for a calendar.
class ItemCover extends StatelessWidget {
  const ItemCover({super.key, required this.item});
  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final kind = ItemKind.fromId(item['kind'] as String?);
    if (kind == ItemKind.calendar) {
      return NestiyCover(seed: strOf(item['id']), art: const KindArt(ItemKind.calendar, size: 36));
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        PagePreview(item: item),
        Positioned(left: 8, bottom: 8, child: KindArt(kind, size: 30)),
      ],
    );
  }
}

/// "2 meetings · 16 Oct", "3 pages · 15 Oct", "8 events".
String itemLine(Map<String, dynamic> item) {
  final kind = ItemKind.fromId(item['kind'] as String?);
  final updated = DateTime.fromMillisecondsSinceEpoch(numOr(item['updatedAt'], 0).toInt());
  final when = shortDate(updated);
  switch (kind) {
    case ItemKind.calendar:
      final n = listOf((item['calendar'] as Map?)?['events']).length;
      return '$n event${n == 1 ? '' : 's'}';
    case ItemKind.minutes:
      final n = meetingCount(item);
      return n > 1 ? '$n meetings · $when' : when;
    case ItemKind.note || ItemKind.design:
      final n = itemPages(item).length;
      return '$n page${n == 1 ? '' : 's'} · $when';
  }
}

/// "Today", "Yesterday", "16 Oct", "16 Oct 2025".
String shortDate(DateTime d, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final days = DateTime(n.year, n.month, n.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${m[d.month - 1]}${d.year == n.year ? '' : ' ${d.year}'}';
}

/// The small round "⋯" menu button on a picture tile.
class TileMenu extends StatelessWidget {
  const TileMenu({super.key, required this.items, required this.onSelected});
  final List<PopupMenuEntry<String>> items;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'More',
      onSelected: onSelected,
      itemBuilder: (_) => items,
      child: Container(
        width: 30,
        height: 30,
        margin: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.92),
          shape: BoxShape.circle,
          boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: const Icon(Icons.more_horiz_rounded, size: 18, color: Color(0xFF222634)),
      ),
    );
  }
}

/// A tab's header, as in My Wallet: the official Nestiy logo, then the title and any actions.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader(
    this.title, {
    super.key,
    this.leading,
    this.trailing,
    this.expandTrailing = false,
    this.newOffice = true,
    this.padding = const EdgeInsets.fromLTRB(18, 14, 8, 6),
  });
  final String title;

  /// The "new Office" button at the end (on every tab).
  final bool newOffice;

  /// Before the logo (for example a back button).
  final Widget? leading;

  /// After the title; with [expandTrailing] it takes the rest of the row (a drop-down).
  final Widget? trailing;
  final bool expandTrailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = trailing;
    return Padding(
      padding: padding,
      child: Row(
        children: [
          ?leading,
          SvgPicture.asset('assets/images/logo.svg', height: 30, key: const ValueKey('header-logo')),
          const SizedBox(width: 10),
          if (expandTrailing)
            Text(title, style: heading(22))
          else
            Expanded(
              child: Text(title, style: heading(22), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          if (t != null && expandTrailing) ...[const SizedBox(width: 12), Expanded(child: t)],
          if (t != null && !expandTrailing) t,
          if (newOffice) const NewOfficeButton(),
        ],
      ),
    );
  }
}

/// The round + button for a new item at the bottom of a tab (the same on every tab).
class AddFab extends StatelessWidget {
  const AddFab({super.key, required this.tooltip, required this.onPressed});
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Container(
    width: 60,
    height: 60,
    // The Glass theme's + button: the green gloss with its glow.
    decoration: BoxDecoration(shape: BoxShape.circle, gradient: Glass.gloss, boxShadow: Glass.glow),
    child: FloatingActionButton(
      heroTag: null,
      tooltip: tooltip,
      backgroundColor: Colors.transparent,
      elevation: 0,
      highlightElevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      shape: const CircleBorder(),
      onPressed: onPressed,
      child: const Icon(Icons.add_rounded, size: 32),
    ),
  );
}

/// Lifts a tab's + button 12 px above the floating glass tab bar (64 high, 12 above the bottom
/// or on the phone's safe area); the tab's Scaffold keeps the button 16 from the bottom.
class AboveTabBar extends StatelessWidget {
  const AboveTabBar({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The phone's real safe area: inside a tab the Scaffold removes the bottom padding.
    final safe = MediaQueryData.fromView(View.of(context)).viewPadding.bottom;
    final barTop = (safe > 0 ? safe : 12) + 64;
    return Padding(
      padding: EdgeInsets.only(bottom: barTop + 12 - 16),
      child: child,
    );
  }
}
