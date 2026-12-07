import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../models/user.dart';
import '../../office/office_doc.dart';
import '../../services/app_prefs.dart';
import '../../services/library.dart';
import '../../widgets/airy.dart';
import '../../widgets/fairy.dart';
import '../../widgets/guest_banner.dart';
import 'nav.dart';
import 'new_sheet.dart';
import 'office_picker.dart';

/// The notes (or designs) in [office] of [kind], filtered by [query], last changed first
/// (or first changed first).
List<Map<String, dynamic>> itemsIn(Map<String, dynamic> office, ItemKind kind, {String query = '', bool newestFirst = true}) {
  final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  final out = [
    for (final it in officeItems(office))
      if (it['kind'] == kind.id && (words.isEmpty || words.every('${it['name']} ${itemTexts(it).join(' ')}'.toLowerCase().contains))) it,
  ];
  int at(Map it) => numOr(it['updatedAt'], 0).toInt();
  out.sort((a, b) => newestFirst ? at(b).compareTo(at(a)) : at(a).compareTo(at(b)));
  return out;
}

/// The Notes and Design tabs: pick an Office at the top, then its notes (or designs) only.
class ItemsTab extends StatefulWidget {
  const ItemsTab({super.key, required this.kind});
  final ItemKind kind;

  @override
  State<ItemsTab> createState() => _ItemsTabState();
}

class _ItemsTabState extends State<ItemsTab> with OfficeTabState {
  ItemKind get kind => widget.kind;
  String get _orderKey => 'smartoffice-${kind.id}-order';

  @override
  String get officePrefKey => 'smartoffice-${kind.id}-office';

  late bool _newestFirst = AppPrefs.get(_orderKey) != 'oldest';
  final _query = TextEditingController();

  String get _title => kind == ItemKind.note ? 'Notes' : 'Design';
  String get _one => kind == ItemKind.note ? 'note' : 'design';

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lib = Library.instance;
    return Scaffold(
      floatingActionButton: officeId == null
          ? null
          : AboveTabBar(
              child: AddFab(
                key: ValueKey('new-${kind.id}'),
                tooltip: 'New $_one',
                onPressed: () => openOffice(officeId!, create: kind),
              ),
            ),
      body: FairyBackdrop(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: refreshOffices,
            child: Obx(() {
              final (:offices, :picked, :office) = officeState();
              final loading = lib.offices.value == null;
              final entries = office == null ? const <Map<String, dynamic>>[] : itemsIn(office, kind, query: _query.text, newestFirst: _newestFirst);
              final total = office == null ? 0 : officeItems(office).where((i) => i['kind'] == kind.id).length;
              return ListView(
                padding: EdgeInsets.only(bottom: 110 + MediaQuery.paddingOf(context).bottom),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  ScreenHeader(_title),
                  const GuestBanner(),
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 80),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (offices.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: NestiyMessage(
                        pose: NestiyPose.sleeping,
                        title: 'No Offices yet',
                        message: 'Start an Office for your team or project; its ${kind.plural} show here.',
                        action: FilledButton.icon(onPressed: () => startNewItem(kind), icon: const Icon(Icons.add), label: Text('New $_one')),
                      ),
                    )
                  else ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                      child: OfficePicker(offices: offices, picked: picked!, onPick: pickOffice, pickerKey: ValueKey('${kind.id}-office-picker')),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: ValueKey('${kind.id}-search'),
                              controller: _query,
                              onChanged: (_) => setState(() {}),
                              textInputAction: TextInputAction.search,
                              decoration: InputDecoration(
                                hintText: 'Search',
                                prefixIcon: const Icon(Icons.search),
                                suffixIcon: _query.text.isEmpty
                                    ? null
                                    : IconButton(tooltip: 'Clear', icon: const Icon(Icons.close), onPressed: () => setState(_query.clear)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            key: ValueKey('${kind.id}-order'),
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52), padding: const EdgeInsets.symmetric(horizontal: 12)),
                            onPressed: () {
                              setState(() => _newestFirst = !_newestFirst);
                              AppPrefs.set(_orderKey, _newestFirst ? 'newest' : 'oldest');
                            },
                            icon: Icon(_newestFirst ? Icons.arrow_downward : Icons.arrow_upward, size: 18),
                            label: Text(_newestFirst ? 'Newest' : 'Oldest'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (office == null)
                      const Padding(
                        padding: EdgeInsets.only(top: 40),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (total == 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 20),
                        child: NestiyMessage(
                          pose: kind == ItemKind.note ? NestiyPose.sleeping : NestiyPose.idea,
                          title: 'No ${kind.plural} yet',
                          message: kind == ItemKind.note ? 'Write your first note in ${picked.name}.' : 'Sketch your first design in ${picked.name}.',
                        ),
                      )
                    else if (entries.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                        child: Text('No ${kind.plural} match “${_query.text.trim()}”.', style: TextStyle(color: AppColors.muted)),
                      )
                    else
                      for (final it in entries)
                        _ItemCard(
                          item: it,
                          onTap: () => openOffice(picked.id, itemId: strOf(it['id']), direct: true),
                        ),
                  ],
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.onTap});
  final Map<String, dynamic> item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final kind = ItemKind.fromId(item['kind'] as String?);
    final name = strOf(item['name']).isEmpty ? kind.label : strOf(item['name']);
    final first = itemTexts(item).firstOrNull ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      child: GlassCard(
        key: ValueKey('${kind.id}-${item['id']}'),
        radius: 22,
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(width: 64, height: 64, child: PagePreview(item: item)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, color: AppColors.deep),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    itemLine(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                  if (first.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
