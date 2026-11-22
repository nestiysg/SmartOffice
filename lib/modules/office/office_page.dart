import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../api/api_client.dart';
import '../../app/theme.dart';
import '../../models/user.dart';
import '../../office/minutes_templates.dart';
import '../../office/calendar_doc.dart';
import '../../office/office_doc.dart';
import '../../services/auth_service.dart';
import '../../services/office_api.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/limit_notice.dart';
import '../../services/library.dart';
import '../../services/plan_rules.dart' show officeBytes;
import '../../widgets/airy.dart';
import '../../widgets/fairy.dart';
import '../../widgets/guest_banner.dart';
import '../editor/item_editor_page.dart';
import '../editor/pdf_export.dart';
import '../minutes/share_minutes_page.dart';
import '../calendar/calendar_page.dart';
import '../calendar/event_editor_page.dart';
import 'new_minutes_sheet.dart';
import 'office_session.dart';
import 'save_status.dart';

/// One Office: its notes, designs and meeting minutes.
class OfficePage extends StatefulWidget {
  const OfficePage({
    super.key,
    required this.office,
    required this.serverUpdatedAt,
    this.isNew = false,
    this.openItemId,
    this.direct = false,
    this.newEventOn,
    this.create,
    this.onOpen,
  });

  /// Route name, so screens deeper in can go back to the Office.
  static const route = '/office';

  final Map<String, dynamic> office;
  final int? serverUpdatedAt;
  final bool isNew;

  /// Opens this item straight away.
  final String? openItemId;

  /// With [openItemId]: show just that item, so Back goes straight back to where it was
  /// opened from (the Calendar or Minutes tab), not to the Office. The Office still saves
  /// its changes when leaving.
  final bool direct;

  /// With [direct] and a calendar: show a new event on this day instead of the calendar, so
  /// saving it goes straight back too.
  final DateTime? newEventOn;

  /// Starts a new item of this kind straight away.
  final ItemKind? create;

  /// Runs once the Office is open (for example to show Ask Nestiy for a task).
  final void Function(OfficeSession session)? onOpen;

  @override
  State<OfficePage> createState() => _OfficePageState();
}

class _OfficePageState extends State<OfficePage> {
  late final OfficeSession session;
  late final StreamSubscription<ApiException> _problems;
  final _auth = Get.find<AuthService>();

  @override
  void initState() {
    super.initState();
    session = Get.put(
      OfficeSession(widget.office, widget.serverUpdatedAt, officeApi: Get.find<OfficeApi>(), auth: _auth),
      tag: strOf(widget.office['id']),
    );
    _problems = session.problems.stream.listen(_onProblem);
    if (widget.isNew) session.changed();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final open = widget.openItemId == null ? null : session.itemById(widget.openItemId!);
      if (open != null && !widget.direct) _open(open);
      if (widget.create != null) _create(widget.create!);
      widget.onOpen?.call(session);
    });
  }

  ItemKind? _filter;

  @override
  void dispose() {
    _problems.cancel();
    Get.delete<OfficeSession>(tag: strOf(widget.office['id']));
    super.dispose();
  }

  Future<void> _onProblem(ApiException e) async {
    if (e.isPlanLimit) {
      await showLimitNotice(AccountLimit.fromError(e, session.rules));
    } else if (e.isConflict) {
      final keep = await Get.dialog<bool>(
        barrierColor: kDialogBarrier,
        AlertDialog(
          icon: Icon(Icons.sync_problem, color: AppColors.amber, size: 32),
          title: const Text('Changed on another device'),
          content: const Text(
            'This Office was saved somewhere else (for example on the website) after you opened it. '
            'Load the latest version, or keep the version on this phone and replace the other one?',
          ),
          actions: [
            TextButton(onPressed: () => Get.back(result: true), child: const Text('Keep this version')),
            TextButton(onPressed: () => Get.back(result: false), child: const Text('Load latest')),
          ],
        ),
        barrierDismissible: false,
      );
      try {
        if (keep == true) {
          await session.keepMine();
        } else {
          await BusyOverlay.run(session.reload, label: 'Loading…');
        }
      } on ApiException catch (err) {
        showMessage(err.message, error: true);
      }
    } else {
      showMessage(e.message, error: true);
    }
  }

  Future<bool> _leave() async {
    final ok = await BusyOverlay.run(() => session.flush(), label: 'Saving…');
    if (ok) return true;
    return confirmDialog(
      'Not saved',
      '${session.saveMessage.value.isNotEmpty ? '${session.saveMessage.value}\n\n' : ''}Leave anyway? Changes that are not saved will be lost.',
      confirm: 'Leave',
    );
  }

  Future<void> _rename() async {
    final name = await textInputDialog('Rename Office', initial: session.name);
    if (name == null || name.isEmpty) return;
    session.office['name'] = name;
    session.changed();
  }

  void _open(Map<String, dynamic> item, {bool startMinutes = false}) {
    if (item['kind'] == ItemKind.calendar.id) {
      Get.to(() => CalendarPage(session: session, itemId: strOf(item['id'])));
      return;
    }
    Get.to(() => ItemEditorPage(session: session, itemId: strOf(item['id']), startMinutes: startMinutes));
  }

  Future<void> _create(ItemKind kind) async {
    if (!session.rules.canCreate(kind)) {
      await showLimitNotice(AccountLimit.forKind(kind));
      return;
    }
    Map<String, dynamic>? item;
    if (kind == ItemKind.minutes) {
      final r = await showNewMinutesSheet(context, earlier: session.items);
      if (r == null) return;
      item = createMinutesItem(r.name, r.when, r.template, previous: r.previous);
      final prev = r.previous;
      if (prev != null) {
        // the previous file now lives inside the new one (one file per meeting series)
        (session.office['items'] as List).remove(prev);
        final carried = numOr(item['carried'], 0).toInt();
        showMessage(
          'Continued from “${strOf(prev['name'])}”${carried > 0 ? ': $carried open action item${carried == 1 ? '' : 's'} carried over' : ''}. '
          'The earlier meeting is on the last pages.',
        );
      }
    } else if (kind == ItemKind.calendar) {
      final name = await textInputDialog('Name your calendar', initial: 'My Calendar', action: 'Create');
      if (name == null) return;
      item = newCalendarItem(name.isEmpty ? 'My Calendar' : name);
    } else {
      final stamp = DateFormat('dd MMM HH:mm').format(DateTime.now());
      final name = await textInputDialog(
        kind == ItemKind.note ? 'Name your note' : 'Name your design',
        initial: '${kind == ItemKind.note ? 'My Note' : 'My Design'} — $stamp',
        action: 'Create',
      );
      if (name == null) return;
      item = newItem(kind, name.isEmpty ? '${kind == ItemKind.note ? 'My Note' : 'My Design'} — $stamp' : name);
    }
    (session.office['items'] as List).add(item);
    session.changed(item: item);
    _open(item, startMinutes: kind == ItemKind.minutes);
  }

  void _showCreateSheet() {
    optionSheet([
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Text('What shall we make?', style: heading(19)),
      ),
      for (final kind in ItemKind.values)
        ListTile(
          leading: KindIcon(kind: kind),
          title: Text(kind.label),
          subtitle: Text(switch (kind) {
            ItemKind.note => 'Lined pages to type and write on, with lists, tables and photos',
            ItemKind.design => 'Grid pages to sketch on: shapes, arrows, pen and text',
            ItemKind.minutes => 'Start a meeting: details, attendees, agenda, notes and actions, step by step',
            ItemKind.calendar => 'Your events and public holidays, with email invitations to guests',
          }),
          onTap: () {
            Get.back();
            _create(kind);
          },
        ),
    ]);
  }

  Future<void> _itemMenu(Map<String, dynamic> item, String action) async {
    switch (action) {
      case 'rename':
        final name = await textInputDialog('Rename', initial: strOf(item['name']));
        if (name == null || name.isEmpty) return;
        item['name'] = name;
        session.changed(item: item);
      case 'pdf':
        await sharePdf(item);
      case 'send':
        if (!await requireAccount('Emailing minutes and reminders')) return;
        await Get.to(() => ShareMinutesPage(session: session, itemId: strOf(item['id'])));
      case 'delete':
        final ok = await confirmDialog('Delete?', 'Delete "${strOf(item['name'])}"? This also removes it from the website and cannot be undone.');
        if (!ok) return;
        (session.office['items'] as List).remove(item);
        session.changed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final only = widget.direct && widget.openItemId != null ? session.itemById(widget.openItemId!) : null;
    if (only != null) {
      final id = strOf(only['id']);
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          if (await _leave() && context.mounted) Navigator.of(context).pop();
        },
        child: only['kind'] == ItemKind.calendar.id
            ? (widget.newEventOn != null ? EventEditorPage(session: session, itemId: id, day: widget.newEventOn!) : CalendarPage(session: session, itemId: id))
            : ItemEditorPage(session: session, itemId: id),
      );
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _leave() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: FloatingActionButton.extended(onPressed: _showCreateSheet, icon: const Icon(Icons.add), label: const Text('New')),
        body: FairyBackdrop(
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
                  child: Row(
                    children: [
                      RoundButton(icon: Icons.arrow_back_rounded, tooltip: 'Back', onTap: () => Navigator.of(context).maybePop()),
                      const Spacer(),
                      SaveStatus(session: session),
                      const SizedBox(width: 6),
                      PopupMenuButton<String>(
                        tooltip: 'Office menu',
                        onSelected: (v) {
                          if (v == 'rename') _rename();
                        },
                        itemBuilder: (_) => const [PopupMenuItem(value: 'rename', child: Text('Rename Office'))],
                        child: const IgnorePointer(child: RoundButton(icon: Icons.more_horiz_rounded)),
                      ),
                    ],
                  ),
                ),
                const GuestBanner(),
                Expanded(child: _itemsList()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<PopupMenuEntry<String>> _menuFor(Map<String, dynamic> item) {
    final kind = ItemKind.fromId(item['kind'] as String?);
    return [
      if (kind == ItemKind.minutes) const PopupMenuItem(value: 'send', child: Text('Email & reminders')),
      const PopupMenuItem(value: 'rename', child: Text('Rename')),
      if (kind != ItemKind.calendar) const PopupMenuItem(value: 'pdf', child: Text('Share as PDF')),
      PopupMenuItem(
        value: 'delete',
        child: Text('Delete', style: TextStyle(color: AppColors.danger)),
      ),
    ];
  }

  Widget _tile(Map<String, dynamic> item, {double size = 148}) {
    final updated = DateTime.fromMillisecondsSinceEpoch(numOr(item['updatedAt'], 0).toInt());
    return CoverTile(
      key: ValueKey('item-${strOf(item['id'])}'),
      size: size,
      cover: ItemCover(item: item),
      title: strOf(item['name']),
      subtitle: itemLine(item),
      badge: shortDate(updated) == 'Today' && ItemKind.fromId(item['kind'] as String?) != ItemKind.calendar ? 'Edited today' : null,
      menu: TileMenu(key: ValueKey('item-menu-${strOf(item['id'])}'), items: _menuFor(item), onSelected: (v) => _itemMenu(item, v)),
      onTap: () => _open(item),
    );
  }

  /// "3 action items due this week" or the next event in this Office's calendars.
  Widget? _comingUp(List<Map<String, dynamic>> items) {
    final today = DateTime.now();
    final mine = [for (final i in items) OfficeItem(strOf(session.office['id']), session.name, i)];
    final tasks = openTasksIn(mine).where((t) => t.due != null && !t.due!.isAfter(today.add(const Duration(days: 7)))).toList();
    if (tasks.isNotEmpty) {
      final t = tasks.first;
      return FeatureCard(
        key: const ValueKey('coming-up'),
        title: '${tasks.length} action item${tasks.length == 1 ? '' : 's'} due this week',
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
        onTap: () {
          if (!mounted) return;
          Get.to(() => ShareMinutesPage(session: session, itemId: t.minutes.id));
        },
      );
    }
    final next = upcomingIn(mine, today, days: 14).where((e) => !e.holiday).firstOrNull;
    if (next == null) return null;
    return FeatureCard(
      key: const ValueKey('coming-up'),
      title: '${next.title} ${dateOnly(next.start) == dateOnly(today) ? 'is today' : 'is coming up'}',
      subtitle: TextSpan(text: eventWhen(next.event)),
      art: TearCalendar.until(next.start, today),
      onTap: () => _open(next.calendar.item),
    );
  }

  Widget _itemsList() {
    return Obx(() {
      session.revision.value;
      final items = session.items..sort((a, b) => numOr(b['updatedAt'], 0).compareTo(numOr(a['updatedAt'], 0)));
      final filter = _filter;
      List<Map<String, dynamic>> ofKind(ItemKind k) => items.where((i) => ItemKind.fromId(i['kind'] as String?) == k).toList();
      final header = <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
          child: GestureDetector(
            onTap: _rename,
            child: Text(
              session.name,
              style: heading(32, weight: FontWeight.w900),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 6),
          child: Text(
            '${items.length} item${items.length == 1 ? '' : 's'} · ${formatBytes(officeBytes(session.office))}',
            style: TextStyle(color: AppColors.muted, fontSize: 14),
          ),
        ),
        KindChips(selected: filter, onChanged: (k) => setState(() => _filter = k)),
      ];
      if (items.isEmpty) {
        return ListView(
          padding: const EdgeInsets.only(bottom: 120),
          children: [
            ...header,
            const SizedBox(height: 30),
            const NestiyMessage(
              pose: NestiyPose.working,
              title: 'Ready when you are',
              message: 'Tap New to start a note, a design or meeting minutes. I’ll keep it saved and in sync with the website.',
            ),
          ],
        );
      }
      if (filter != null) {
        final list = ofKind(filter);
        return ListView(
          padding: const EdgeInsets.only(bottom: 120),
          children: [
            ...header,
            const SizedBox(height: 14),
            if (list.isEmpty)
              NestiyMessage(pose: NestiyPose.sleeping, title: 'No ${filter.plural} here yet', message: 'Tap New to start one.')
            else
              TileGrid(
                count: list.length,
                builder: (size, i) => _tile(list[i], size: size),
              ),
          ],
        );
      }
      final coming = _comingUp(items);
      Widget section(String title, ItemKind kind) {
        final list = ofKind(kind);
        if (list.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionTitle(title, onMore: () => setState(() => _filter = kind)),
            TileRow(children: [for (final i in list) _tile(i)]),
          ],
        );
      }

      return ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          ...header,
          ?coming,
          section('Meeting minutes', ItemKind.minutes),
          section('Notes', ItemKind.note),
          section('Designs', ItemKind.design),
          section('Calendars', ItemKind.calendar),
        ],
      );
    });
  }
}

class KindIcon extends StatelessWidget {
  const KindIcon({super.key, required this.kind, this.size = 48});
  final ItemKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(size * 0.3)),
      padding: EdgeInsets.all(size * 0.14),
      child: KindArt(kind, size: size * 0.72),
    );
  }
}
