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
import '../../widgets/fairy.dart';
import '../../widgets/guest_banner.dart';
import '../editor/item_editor_page.dart';
import '../editor/pdf_export.dart';
import '../minutes/share_minutes_page.dart';
import '../calendar/calendar_page.dart';
import 'new_minutes_sheet.dart';
import 'office_session.dart';
import 'save_status.dart';

/// One Office: its notes, designs and meeting minutes.
class OfficePage extends StatefulWidget {
  const OfficePage({super.key, required this.office, required this.serverUpdatedAt, this.isNew = false});

  /// Route name, so screens deeper in can go back to the Office.
  static const route = '/office';

  final Map<String, dynamic> office;
  final int? serverUpdatedAt;
  final bool isNew;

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
  }

  @override
  void dispose() {
    _problems.cancel();
    Get.delete<OfficeSession>(tag: strOf(widget.office['id']));
    super.dispose();
  }

  Future<void> _onProblem(ApiException e) async {
    if (e.isPlanLimit) {
      await showPlanLimit(e.message, _auth.user.value!.plan);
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
    final block = session.rules.blockCreate(kind);
    if (block != null) {
      await showPlanLimit(block, _auth.user.value!.plan);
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
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _leave() && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Obx(() {
            session.revision.value;
            return GestureDetector(
              onTap: _rename,
              child: Text(session.name, overflow: TextOverflow.ellipsis),
            );
          }),
          actions: [
            SaveStatus(session: session),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'rename') _rename();
              },
              itemBuilder: (_) => const [PopupMenuItem(value: 'rename', child: Text('Rename Office'))],
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(onPressed: _showCreateSheet, icon: const Icon(Icons.add), label: const Text('New')),
        body: FairyBackdrop(
          child: Column(
            children: [
              const GuestBanner(),
              Expanded(child: _itemsList()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _itemsList() {
    return Obx(() {
      session.revision.value;
      final items = session.items..sort((a, b) => numOr(b['updatedAt'], 0).compareTo(numOr(a['updatedAt'], 0)));
      if (items.isEmpty) {
        return const Center(
          child: SingleChildScrollView(
            child: NestiyMessage(
              pose: NestiyPose.working,
              title: 'Ready when you are',
              message: 'Tap New to start a note, a design or meeting minutes. I’ll keep it saved and in sync with the website.',
            ),
          ),
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          final item = items[i];
          final kind = ItemKind.fromId(item['kind'] as String?);
          final updated = DateTime.fromMillisecondsSinceEpoch(numOr(item['updatedAt'], 0).toInt());
          return GlassCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
              leading: KindIcon(kind: kind),
              title: Text(
                strOf(item['name']),
                style: heading(16.5, weight: FontWeight.w800),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text('${itemSubtitle(item)} · ${DateFormat.yMMMd().format(updated)}'),
              onTap: () => _open(item),
              trailing: PopupMenuButton<String>(
                onSelected: (v) => _itemMenu(item, v),
                itemBuilder: (_) => [
                  if (kind == ItemKind.minutes) const PopupMenuItem(value: 'send', child: Text('Email & reminders')),
                  const PopupMenuItem(value: 'rename', child: Text('Rename')),
                  if (kind != ItemKind.calendar) const PopupMenuItem(value: 'pdf', child: Text('Share as PDF')),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete', style: TextStyle(color: AppColors.danger)),
                  ),
                ],
              ),
            ),
          );
        },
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
    final (IconData icon, List<Color> colors) = switch (kind) {
      ItemKind.note => (Icons.edit_note_rounded, [Color(0xFF8CCBE6), AppColors.blue]),
      ItemKind.design => (Icons.auto_awesome_mosaic_rounded, const [Color(0xFFD3C7F7), Color(0xFF9D8DE4)]),
      ItemKind.minutes => (Icons.groups_rounded, const [Color(0xFFFCC9A4), Color(0xFFEE8D72)]),
      ItemKind.calendar => (Icons.calendar_month_rounded, const [Color(0xFF9FE0D8), Color(0xFF4FB3C9)]),
    };
    return ClayTile(icon: icon, colors: colors, size: size);
  }
}
