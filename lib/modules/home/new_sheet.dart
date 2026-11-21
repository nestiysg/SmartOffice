import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../models/user.dart';
import '../../office/office_doc.dart';
import '../../services/library.dart';
import '../../widgets/airy.dart';
import '../../widgets/dialogs.dart';
import '../office/office_page.dart';
import 'nav.dart';

/// The "new Office" button at the top of every tab.
class NewOfficeButton extends StatelessWidget {
  const NewOfficeButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('header-new-office'),
    tooltip: 'New Office',
    onPressed: newOfficeFlow,
    icon: Icon(Icons.add_business_outlined, color: AppColors.primary),
  );
}

/// Asks for a name and opens a new, empty Office.
Future<void> newOfficeFlow({ItemKind? create}) async {
  final name = await textInputDialog('New Office', initial: 'My Office', action: 'Create');
  if (name == null) return;
  final office = newOffice(name.isEmpty ? 'My Office' : name);
  await Get.to(
    () => OfficePage(office: office, serverUpdatedAt: null, isNew: true, create: create),
    routeName: OfficePage.route,
  );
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
