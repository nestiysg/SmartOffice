import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../services/auth_service.dart';
import '../account/account_page.dart';
import '../offices/offices_page.dart';
import 'ask_tab.dart';
import 'calendar_tab.dart';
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
        HomeTab.ask => 2,
        HomeTab.account => 3,
      };
      return Scaffold(
        body: IndexedStack(index: index, children: const [OfficesPage(), CalendarTab(), AskTab(), AccountPage()]),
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

class _TabBar extends StatelessWidget {
  const _TabBar({required this.tab, required this.onTap});
  final HomeTab tab;
  final ValueChanged<HomeTab> onTap;

  @override
  Widget build(BuildContext context) {
    final auth = Get.find<AuthService>();
    Widget item(HomeTab t, String label, IconData icon, IconData on, {Widget? custom}) {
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
                custom ?? Icon(active ? on : icon, size: 27, color: color),
                const SizedBox(height: 4),
                Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color)),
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
            item(HomeTab.offices, 'Offices', Icons.home_outlined, Icons.home_rounded),
            item(HomeTab.calendar, 'Calendar', Icons.calendar_month_outlined, Icons.calendar_month_rounded),
            item(HomeTab.newItem, 'New', Icons.add_box_outlined, Icons.add_box_rounded),
            item(HomeTab.ask, 'Ask Nestiy', Icons.auto_awesome_outlined, Icons.auto_awesome),
            item(HomeTab.account, 'Account', Icons.person_outline, Icons.person, custom: avatar),
          ],
        ),
      ),
    );
  }
}
