import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../services/auth_service.dart';
import '../account/account_page.dart';
import '../offices/offices_page.dart';
import 'calendar_tab.dart';
import 'minutes_tab.dart';
import 'nav.dart';
import 'new_sheet.dart';

/// The signed-in app: Offices, Calendar, New, Ask Nestiy and Account tabs.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final ShellController _shell = Get.put(ShellController());

  @override
  void dispose() {
    Get.delete<ShellController>();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final tab = _shell.tab.value;
      final index = switch (tab) {
        HomeTab.offices || HomeTab.newItem => 0,
        HomeTab.calendar => 1,
        HomeTab.minutes => 2,
        HomeTab.account => 3,
      };
      return Scaffold(
        body: IndexedStack(index: index, children: const [OfficesPage(), CalendarTab(), MinutesTab(), AccountPage()]),
        bottomNavigationBar: _TabBar(
          tab: tab,
          onTap: (t) {
            if (t == HomeTab.newItem) {
              showNewSheet();
            } else {
              _shell.tab.value = t;
            }
          },
        ),
      );
    });
  }
}

/// The tab icons: rounded line drawings, as in the approved design.
const _icons = {
  HomeTab.offices:
      '<svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M3 11l9-7 9 7"/><path d="M5 10v9a1 1 0 001 1h4v-6h4v6h4a1 1 0 001-1v-9"/></svg>',
  HomeTab.calendar:
      '<svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round">'
      '<rect x="3.5" y="5" width="17" height="15.5" rx="3"/><path d="M3.5 10h17M8 3v4M16 3v4"/></svg>',
  HomeTab.newItem:
      '<svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round">'
      '<rect x="3.5" y="3.5" width="17" height="17" rx="5"/><path d="M12 8v8M8 12h8"/></svg>',
  HomeTab.minutes:
      '<svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M7 3.5h7l4.5 4.5v11a1.5 1.5 0 01-1.5 1.5H7A1.5 1.5 0 015.5 19V5A1.5 1.5 0 017 3.5z"/>'
      '<path d="M14 3.5V8h4.5M9 12h6M9 15.5h6"/></svg>',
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
                Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
              ],
            ),
          ),
        ),
      );
    }

    final u = auth.user.value;
    final initial = (u == null || u.guest) ? '' : (u.name.trim().isNotEmpty ? u.name.trim()[0] : u.email.isNotEmpty ? u.email[0] : '').toUpperCase();
    final avatar = Container(
      width: 27,
      height: 27,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(colors: [Color(0xFFBFE0F6), Color(0xFFF2C9E4)]),
        border: tab == HomeTab.account ? Border.all(color: AppColors.primary, width: 2) : null,
      ),
      alignment: Alignment.center,
      child: initial.isEmpty
          ? const Icon(Icons.person_rounded, size: 18, color: Color(0xFF2F3A68))
          : Text(initial, style: const TextStyle(fontFamily: kHeadingFont, fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF2F3A68))),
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
            item(HomeTab.offices, 'Offices'),
            item(HomeTab.calendar, 'Calendar'),
            item(HomeTab.newItem, 'New'),
            item(HomeTab.minutes, 'Minutes'),
            item(HomeTab.account, 'Account', custom: avatar),
          ],
        ),
      ),
    );
  }
}
