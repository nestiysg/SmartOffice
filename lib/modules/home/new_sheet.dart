import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../models/user.dart';
import '../../office/office_doc.dart';
import '../../services/library.dart';
import '../../widgets/airy.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/fairy.dart';
import '../office/office_page.dart';
import 'nav.dart';

/// The "New" tab: a new Office, or a new note, meeting, design or calendar.
Future<void> showNewSheet() async {
  final pick = await optionSheet<Object>([
    Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Text('What shall we make?', style: heading(19)),
    ),
    for (final kind in const [ItemKind.minutes, ItemKind.note, ItemKind.design, ItemKind.calendar])
      ListTile(
        leading: KindArt(kind, size: 40),
        title: Text(kind == ItemKind.minutes ? 'Meeting minutes' : kind.label),
        subtitle: Text(switch (kind) {
          ItemKind.note => 'Lined pages to type and write on',
          ItemKind.design => 'Grid pages to sketch and measure on',
          ItemKind.minutes => 'Start a meeting, step by step',
          ItemKind.calendar => 'Events and public holidays',
        }),
        onTap: () => Get.back(result: kind),
      ),
    ListTile(
      leading: const SizedBox(width: 40, height: 40, child: Nestiy(NestiyPose.front, size: 40)),
      title: const Text('New Office'),
      subtitle: const Text('A place for a team, a client or a project'),
      onTap: () => Get.back(result: 'office'),
    ),
  ]);
  if (pick == 'office') {
    await newOfficeFlow();
  } else if (pick is ItemKind) {
    await startNewItem(pick);
  }
}

/// Asks for a name and opens a new, empty Office.
Future<void> newOfficeFlow({ItemKind? create}) async {
  final name = await textInputDialog('New Office', initial: 'My Office', action: 'Create');
  if (name == null) return;
  final office = newOffice(name.isEmpty ? 'My Office' : name);
  await Get.to(() => OfficePage(office: office, serverUpdatedAt: null, isNew: true, create: create), routeName: OfficePage.route);
  Library.instance.reload();
}

/// Starts a new item of [kind]: in the only Office, or the one picked.
Future<void> startNewItem(ItemKind kind) async {
  final offices = Library.instance.offices.value ?? const [];
  if (offices.isEmpty) return newOfficeFlow(create: kind);
  if (offices.length == 1) return openOffice(offices.first.id, create: kind);
  final id = await optionSheet<String>([
    Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Text('Which Office?', style: heading(19)),
    ),
    for (final o in offices)
      ListTile(
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(width: 44, height: 44, child: NestiyCover(seed: o.id)),
        ),
        title: Text(o.name),
        subtitle: Text('${o.itemCount} item${o.itemCount == 1 ? '' : 's'}'),
        onTap: () => Get.back(result: o.id),
      ),
  ]);
  if (id != null) await openOffice(id, create: kind);
}
