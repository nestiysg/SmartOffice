import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../api/api_client.dart';
import '../../app/theme.dart';
import '../../models/user.dart';
import '../../office/calendar_doc.dart';
import '../../office/office_doc.dart';
import '../../services/auth_service.dart';
import '../../services/library.dart';
import '../../services/office_api.dart';
import '../../widgets/airy.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/country_picker.dart';
import '../../widgets/fairy.dart';
import '../../widgets/guest_banner.dart';
import '../account/account_page.dart';
import '../home/ask_tab.dart';
import '../home/calendar_tab.dart';
import '../home/nav.dart';
import '../home/search_page.dart';
import '../office/office_page.dart';

/// Older accounts and Google / Apple sign-ups have no country yet: ask once.
Future<void> askCountry() async {
  final auth = Get.find<AuthService>();
  final u = auth.user.value;
  if (u == null || u.guest || u.country.isNotEmpty) return;
  String? country = deviceCountry();
  await Get.dialog<void>(
    barrierDismissible: false,
    barrierColor: kDialogBarrier,
    StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        icon: const Nestiy(NestiyPose.hello, size: 96),
        title: const Text('Where are you based?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Your country goes with your account, so calendars can show your public holidays.'),
            const SizedBox(height: 14),
            CountryField(value: country, onChanged: (c) => setLocal(() => country = c)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final c = country;
              if (c == null || c.isEmpty) return;
              try {
                await auth.updateCountry(c);
                Get.back();
              } on ApiException catch (e) {
                if (e.isOutdatedServer) {
                  // The website isn't updated yet: use the country on this phone for now
                  // (and ask again once the website can keep it).
                  auth.user.value = auth.user.value?.copyWith(country: c);
                  Get.back();
                } else {
                  showMessage(e.message, error: true);
                }
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

/// The Offices page (from the Me tab): search, what's coming up, the Offices, Nestiy's
/// tips and the items worked on last. Everything this account has saved, on the
/// website or in the app.
class OfficesPage extends StatefulWidget {
  const OfficesPage({super.key});

  @override
  State<OfficesPage> createState() => _OfficesPageState();
}

class _OfficesPageState extends State<OfficesPage> {
  final _auth = Get.find<AuthService>();
  final _officeApi = Get.find<OfficeApi>();
  final _lib = Library.instance;

  /// The chip picked: null = All.
  ItemKind? _kind;

  /// "See all" Offices.
  bool _allOffices = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _auth.refresh().catchError((_) {}); // usage may have changed on the website
    await _lib.reload();
  }

  Future<void> _create() async {
    final name = await textInputDialog('New Office', initial: 'My Office', action: 'Create');
    if (name == null) return;
    final office = newOffice(name.isEmpty ? 'My Office' : name);
    await Get.to(() => OfficePage(office: office, serverUpdatedAt: null, isNew: true), routeName: OfficePage.route);
    _load();
  }

  /// An Office has no page of its own: tapping one offers what can be done with it.
  Future<void> _officeSheet(OfficeSummary o) async {
    final v = await optionSheet<String>([
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Text(o.name, style: heading(19)),
      ),
      ListTile(
        key: const ValueKey('office-new-item'),
        leading: const Icon(Icons.add_rounded),
        title: const Text('New item here'),
        onTap: () => Get.back(result: 'new'),
      ),
      ListTile(
        key: const ValueKey('office-rename'),
        leading: const Icon(Icons.edit_outlined),
        title: const Text('Rename Office'),
        onTap: () => Get.back(result: 'rename'),
      ),
      ListTile(
        key: const ValueKey('office-delete'),
        leading: Icon(Icons.delete_outline, color: AppColors.danger),
        title: Text('Delete Office', style: TextStyle(color: AppColors.danger)),
        onTap: () => Get.back(result: 'delete'),
      ),
    ]);
    if (v != null) await _officeAction(o, v);
  }

  Future<void> _officeAction(OfficeSummary o, String action) async {
    switch (action) {
      case 'new':
        await openOffice(o.id); // asks what to make, then opens it
      case 'rename':
        await _renameOffice(o);
      case 'delete':
        await _delete(o);
    }
  }

  Future<void> _renameOffice(OfficeSummary o) async {
    final name = await textInputDialog('Rename Office', initial: o.name);
    if (name == null || name.trim().isEmpty || name.trim() == o.name) return;
    try {
      await BusyOverlay.run(() async {
        final loaded = await _officeApi.get(o.id);
        loaded.office['name'] = name.trim();
        await _officeApi.save(loaded.office, baseUpdatedAt: loaded.serverUpdatedAt);
      }, label: 'Renaming…');
      showMessage('Office renamed.');
    } on ApiException catch (e) {
      showMessage(e.message, error: true);
    }
    _load();
  }

  Future<void> _delete(OfficeSummary o) async {
    final ok = await confirmDialog('Delete Office?', 'Delete "${o.name}" and everything in it? This also removes it from the website and cannot be undone.');
    if (!ok) return;
    try {
      final plan = await _officeApi.delete(o.id);
      _auth.updatePlan(plan);
      showMessage('Office deleted.');
    } on ApiException catch (e) {
      showMessage(e.message, error: true);
    }
    _load();
  }

  void _goTab(HomeTab tab, Widget Function() page) {
    if (!showTab(tab)) Get.to(page);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FairyBackdrop(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: _load,
            child: Obx(() {
              final offices = _lib.offices.value;
              _lib.docs.length;
              final error = _lib.error.value;
              final u = _auth.user.value;
              return ListView(
                padding: const EdgeInsets.only(bottom: 40),
                children: [
                  ScreenHeader('Offices', leading: Navigator.of(context).canPop() ? const BackButton() : null),
                  SearchPill(hint: 'Search notes, minutes, events', onTap: () => Get.to(() => const SearchPage())),
                  KindChips(
                    selected: _kind,
                    onChanged: (k) => setState(() {
                      _kind = k;
                      _allOffices = false;
                    }),
                  ),
                  const GuestBanner(),
                  if (u != null && u.mustChangePassword)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                      child: Card(
                        color: AppColors.notice,
                        child: ListTile(
                          leading: Icon(Icons.lock_reset, color: AppColors.amber),
                          title: const Text('Please choose a new password'),
                          subtitle: const Text('Your password was reset by an administrator.'),
                          onTap: () => Get.to(() => const AccountPage()),
                        ),
                      ),
                    ),
                  if (error != null && offices == null)
                    NestiyMessage(
                      pose: NestiyPose.oops,
                      title: 'I can’t reach your Offices',
                      message: error,
                      action: OutlinedButton(onPressed: _load, child: const Text('Try again')),
                    )
                  else if (offices == null)
                    const Padding(
                      padding: EdgeInsets.only(top: 80),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_kind != null)
                    ..._kindView(_kind!)
                  else if (_allOffices)
                    ..._officesGrid(offices)
                  else
                    ..._home(offices, u),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _officeTile(OfficeSummary o, {double size = 148}) {
    return CoverTile(
      key: ValueKey('office-${o.id}'),
      size: size,
      cover: NestiyCover(seed: o.id),
      title: o.name,
      subtitle: '${o.itemCount} item${o.itemCount == 1 ? '' : 's'} · ${shortDate(o.updatedAt)}',
      menu: TileMenu(
        items: [
          const PopupMenuItem(value: 'new', child: Text('New item here')),
          const PopupMenuItem(value: 'rename', child: Text('Rename Office')),
          PopupMenuItem(
            value: 'delete',
            child: Text('Delete Office', style: TextStyle(color: AppColors.danger)),
          ),
        ],
        onSelected: (v) => _officeAction(o, v),
      ),
      onTap: () => _officeSheet(o),
    );
  }

  Widget _newOfficeTile({double size = 148}) {
    return CoverTile(
      key: const ValueKey('new-office'),
      size: size,
      cover: ColoredBox(
        color: AppColors.soft,
        child: Center(child: Icon(Icons.add_rounded, size: 46, color: AppColors.deep)),
      ),
      title: 'New Office',
      subtitle: 'Start a new one',
      onTap: _create,
    );
  }

  Widget _itemTile(OfficeItem i, {double size = 186}) {
    return CoverTile(
      key: ValueKey('recent-${i.id}'),
      size: size,
      cover: ItemCover(item: i.item),
      title: i.name,
      subtitle: '${i.kind.label} · ${i.officeName}',
      badge: shortDate(i.updated) == 'Today' && i.kind != ItemKind.calendar ? 'Edited today' : null,
      onTap: () => openOffice(i.officeId, itemId: i.id, direct: true),
    );
  }

  /// The big card at the top: the next event, the tasks due soon, or a hello.
  Widget _comingUp(String firstName) {
    final today = DateTime.now();
    final next = _lib.upcoming(today, days: 14).where((e) => !e.holiday).firstOrNull;
    if (next != null) {
      final loc = strOf(next.event['location']);
      final allDay = next.event['allDay'] == true;
      return FeatureCard(
        key: const ValueKey('coming-up'),
        title: '${next.title}\n${dateOnly(next.start) == dateOnly(today) ? 'is today' : 'is coming up'}',
        subtitle: TextSpan(
          children: [
            TextSpan(
              text: '${DateFormat('EEE d MMM').format(next.start)}${allDay ? '' : ' · ${DateFormat.jm().format(next.start)}'}',
              style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.deep),
            ),
            if (loc.isNotEmpty) TextSpan(text: ' · $loc'),
          ],
        ),
        art: TearCalendar.until(next.start, today),
        onTap: () => openOffice(next.calendar.officeId, itemId: next.calendar.id, direct: true),
      );
    }
    final soon = _lib.openTasks().where((t) => t.due != null && !t.due!.isAfter(today.add(const Duration(days: 7)))).toList();
    if (soon.isNotEmpty) {
      final t = soon.first;
      return FeatureCard(
        key: const ValueKey('coming-up'),
        title: '${soon.length} action item${soon.length == 1 ? '' : 's'}\ndue this week',
        subtitle: TextSpan(
          children: [
            TextSpan(
              text: t.task.text,
              style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.deep),
            ),
            TextSpan(text: ' · due ${DateFormat('EEE d MMM').format(t.due!)}'),
          ],
        ),
        art: TearCalendar.until(t.due!, today),
        onTap: () => Get.to(() => const AskTab()),
      );
    }
    return FeatureCard(
      key: const ValueKey('coming-up'),
      title: '${firstName.isEmpty ? 'Hi there' : 'Hi $firstName'}! What shall we work on today?',
      subtitle: const TextSpan(text: 'Start a meeting, a note or a design. Everything stays in sync with the website.'),
      art: const Nestiy(NestiyPose.hello, size: 96),
    );
  }

  List<Widget> _home(List<OfficeSummary> offices, AppUser? u) {
    final first = (u?.name ?? '').trim().split(' ').first;
    if (offices.isEmpty) {
      return [
        _comingUp(first),
        const SizedBox(height: 20),
        NestiyMessage(
          pose: NestiyPose.sleeping,
          title: 'No Offices yet',
          message:
              'An Office holds your notes, designs, meeting minutes and calendars. '
              'Start one${_auth.isGuest ? '.' : '; it appears on the website too.'}',
          action: FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add), label: const Text('New Office')),
        ),
      ];
    }
    final recent = _lib.recent().take(8).toList();
    final hasHolidays = _lib.allItems.any((i) => i.kind == ItemKind.calendar && holidaysOn(i.item));
    return [
      _comingUp(first),
      SectionTitle('Your Offices', onMore: () => setState(() => _allOffices = true)),
      TileRow(children: [for (final o in offices) _officeTile(o), _newOfficeTile()]),
      const SizedBox(height: 26),
      SizedBox(
        height: 172,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          children: [
            PromoCard(
              key: const ValueKey('promo-ask'),
              title: 'Stuck on a task?\nAsk Nestiy for next steps',
              action: 'Try it now',
              pose: NestiyPose.idea,
              onTap: () => Get.to(() => const AskTab()),
            ),
            const SizedBox(width: 14),
            PromoCard(
              title: hasHolidays ? 'Events and holidays in one place' : 'Public holidays in your calendar',
              action: hasHolidays ? 'Open calendar' : 'Turn on',
              pose: NestiyPose.celebrate,
              onTap: () => _goTab(HomeTab.calendar, () => const CalendarTab()),
            ),
          ],
        ),
      ),
      if (recent.isNotEmpty) ...[
        SectionTitle('Pick up where you left off', onMore: () => setState(() => _kind = recent.first.kind)),
        TileRow(height: 256, children: [for (final i in recent) _itemTile(i)]),
      ],
    ];
  }

  List<Widget> _officesGrid(List<OfficeSummary> offices) => [
    SectionTitle('All Offices', onMore: null, padding: const EdgeInsets.fromLTRB(22, 18, 18, 14)),
    TileGrid(
      count: offices.length + 1,
      builder: (size, i) => i < offices.length ? _officeTile(offices[i], size: size) : _newOfficeTile(size: size),
    ),
  ];

  List<Widget> _kindView(ItemKind kind) {
    final items = _lib.recent(kind: kind);
    return [
      SectionTitle(switch (kind) {
        ItemKind.note => 'Your notes',
        ItemKind.design => 'Your designs',
        ItemKind.minutes => 'Your meeting minutes',
        ItemKind.calendar => 'Your calendars',
      }, padding: const EdgeInsets.fromLTRB(22, 18, 18, 14)),
      if (items.isEmpty)
        NestiyMessage(pose: NestiyPose.sleeping, title: 'No ${kind.plural} yet', message: 'Open an Office and tap New to start one.')
      else
        TileGrid(
          count: items.length,
          builder: (size, i) => _itemTile(items[i], size: size),
        ),
    ];
  }
}
