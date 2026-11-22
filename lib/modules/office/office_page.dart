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
import '../../widgets/airy.dart';
import '../../widgets/fairy.dart';
import '../editor/item_editor_page.dart';
import '../calendar/calendar_page.dart';
import '../calendar/event_editor_page.dart';
import 'new_minutes_sheet.dart';
import 'office_session.dart';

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

  /// The item shown (there is no Office page of its own any more: an Office opens on an item).
  String? _shownId;
  bool _startMinutes = false;

  @override
  void initState() {
    super.initState();
    session = Get.put(
      OfficeSession(widget.office, widget.serverUpdatedAt, officeApi: Get.find<OfficeApi>(), auth: _auth),
      tag: strOf(widget.office['id']),
    );
    _problems = session.problems.stream.listen(_onProblem);
    if (widget.isNew) session.changed();
    _shownId = widget.openItemId != null && session.itemById(widget.openItemId!) != null ? widget.openItemId : null;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (_shownId == null) {
        // a new item: of the kind asked for, or picked from a list
        final kind = widget.create ?? await _pickKind();
        final made = kind != null && await _create(kind);
        if (!made && mounted) {
          if (await _leave() && mounted) Navigator.of(context).pop();
          return;
        }
      }
      widget.onOpen?.call(session);
    });
  }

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

  /// Makes a new item of [kind] and shows it here; false when nothing was made.
  Future<bool> _create(ItemKind kind) async {
    if (!session.rules.canCreate(kind)) {
      await showLimitNotice(AccountLimit.forKind(kind));
      return false;
    }
    Map<String, dynamic>? item;
    if (kind == ItemKind.minutes) {
      final r = await showNewMinutesSheet(context, earlier: session.items);
      if (r == null) return false;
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
      if (name == null) return false;
      item = newCalendarItem(name.isEmpty ? 'My Calendar' : name);
    } else {
      final stamp = DateFormat('dd MMM HH:mm').format(DateTime.now());
      final name = await textInputDialog(
        kind == ItemKind.note ? 'Name your note' : 'Name your design',
        initial: '${kind == ItemKind.note ? 'My Note' : 'My Design'} — $stamp',
        action: 'Create',
      );
      if (name == null) return false;
      item = newItem(kind, name.isEmpty ? '${kind == ItemKind.note ? 'My Note' : 'My Design'} — $stamp' : name);
    }
    (session.office['items'] as List).add(item);
    session.changed(item: item);
    if (mounted) {
      setState(() {
        _shownId = strOf(item!['id']);
        _startMinutes = kind == ItemKind.minutes;
      });
    }
    return true;
  }

  /// "What shall we make?" for an Office opened without an item (for example a new Office).
  Future<ItemKind?> _pickKind() => optionSheet<ItemKind>([
    Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Text('What shall we make in ${session.name}?', style: heading(19)),
    ),
    for (final kind in ItemKind.values)
      ListTile(
        key: ValueKey('make-${kind.id}'),
        leading: KindArt(kind, size: 40),
        title: Text(kind.label),
        subtitle: Text(switch (kind) {
          ItemKind.note => 'Lined pages to type and write on, with lists, tables and photos',
          ItemKind.design => 'Grid pages to sketch on: shapes, arrows, pen and text',
          ItemKind.minutes => 'Start a meeting: details, attendees, agenda, notes and actions, step by step',
          ItemKind.calendar => 'Your events and public holidays, with email invitations to guests',
        }),
        onTap: () => Get.back(result: kind),
      ),
  ]);

  @override
  Widget build(BuildContext context) {
    final id = _shownId;
    final only = id == null ? null : session.itemById(id);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _leave() && context.mounted) Navigator.of(context).pop();
      },
      child: only == null
          ? Scaffold(
              appBar: AppBar(title: Text(session.name)),
              body: const FairyBackdrop(child: SizedBox.expand()),
            )
          : only['kind'] == ItemKind.calendar.id
          ? (widget.newEventOn != null && id == widget.openItemId
                ? EventEditorPage(session: session, itemId: id!, day: widget.newEventOn!)
                : CalendarPage(session: session, itemId: id!))
          : ItemEditorPage(key: ValueKey(id), session: session, itemId: id!, startMinutes: _startMinutes),
    );
  }
}
