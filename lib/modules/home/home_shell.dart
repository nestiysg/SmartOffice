import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../services/auth_service.dart';
import '../account/account_page.dart';
import '../../models/user.dart';
import '../../services/library.dart';
import '../offices/offices_page.dart' show askCountry;
import 'calendar_tab.dart';
import 'items_tab.dart';
import 'minutes_tab.dart';
import 'nav.dart';

/// The signed-in app: Calendar, Minutes, Notes, Design and Me tabs.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final ShellController _shell = Get.put(ShellController());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Get.find<AuthService>().refresh().catchError((_) {}); // usage may have changed on the website
      Library.instance.reload();
      askCountry();
    });
  }

  @override
  void dispose() {
    Get.delete<ShellController>();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final tab = _shell.tab.value;
      return Scaffold(
        body: IndexedStack(
          index: tab.index,
          children: const [
            CalendarTab(),
            MinutesTab(),
            ItemsTab(kind: ItemKind.note),
            ItemsTab(kind: ItemKind.design),
            AccountPage(),
          ],
        ),
        bottomNavigationBar: _TabBar(tab: tab, onTap: (t) => _shell.tab.value = t),
      );
    });
  }
}

/// The tab icons: rounded line drawings, as in the approved design.
const _icons = {
  HomeTab.calendar:
      '<svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round">'
      '<rect x="3.5" y="5" width="17" height="15.5" rx="3"/><path d="M3.5 10h17M8 3v4M16 3v4"/></svg>',
  HomeTab.minutes:
      '<svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M7 3.5h7l4.5 4.5v11a1.5 1.5 0 01-1.5 1.5H7A1.5 1.5 0 015.5 19V5A1.5 1.5 0 017 3.5z"/>'
      '<path d="M14 3.5V8h4.5M9 12h6M9 15.5h6"/></svg>',
  HomeTab.notes:
      '<svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="4.5" y="3.5" width="15" height="17" rx="2.5"/><path d="M8 8.5h8M8 12h8M8 15.5h5"/></svg>',
  HomeTab.design:
      '<svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 20l1-4L16 5l3 3L8 19z"/><path d="M14 7l3 3"/><path d="M4 20h16"/></svg>',
};

class _TabBar extends StatelessWidget {
  const _TabBar({required this.tab, required this.onTap});
  final HomeTab tab;
  final ValueChanged<HomeTab> onTap;

  @override
  Widget build(BuildContext context) {
    final auth = Get.find<AuthService>();
    Widget item(HomeTab t, String label, {Widget? custom}) {
      final active = tab == t;
      final color = active ? AppColors.primary : AppColors.muted;
      return Expanded(
        child: InkResponse(
          key: ValueKey('tab-${t.name}'),
          onTap: () => onTap(t),
          child: Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                custom ?? SvgPicture.string(_icons[t]!, width: 28, height: 28, colorFilter: ColorFilter.mode(color, BlendMode.srcIn)),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final u = auth.user.value;
    final initial = (u == null || u.guest)
        ? ''
        : (u.name.trim().isNotEmpty
                  ? u.name.trim()[0]
                  : u.email.isNotEmpty
                  ? u.email[0]
                  : '')
              .toUpperCase();
    final avatar = Container(
      width: 27,
      height: 27,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(colors: [Color(0xFFDCEFDD), Color(0xFFA5D6A7)]),
        border: tab == HomeTab.account ? Border.all(color: AppColors.primary, width: 2) : null,
      ),
      alignment: Alignment.center,
      child: initial.isEmpty
          ? const Icon(Icons.person_rounded, size: 18, color: Color(0xFF1B5E20))
          : Text(
              initial,
              style: const TextStyle(fontFamily: kHeadingFont, fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF1B5E20)),
            ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.bar,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            item(HomeTab.calendar, 'Calendar'),
            item(HomeTab.minutes, 'Minutes'),
            item(HomeTab.notes, 'Notes'),
            item(HomeTab.design, 'Design'),
            item(HomeTab.account, 'Me', custom: avatar),
          ],
        ),
      ),
    );
  }
}
