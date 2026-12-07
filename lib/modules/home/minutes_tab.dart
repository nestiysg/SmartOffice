import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../models/user.dart';
import '../../office/minutes_share.dart';
import '../../office/office_doc.dart';
import '../../services/app_prefs.dart';
import '../../services/library.dart';
import '../../widgets/airy.dart';
import '../../widgets/fairy.dart';
import '../../widgets/guest_banner.dart';
import 'ask_tab.dart';
import '../../record/nestiy_record_page.dart';
import 'nav.dart';
import 'office_picker.dart';
import 'new_sheet.dart';

/// A meeting-minutes item with the time of its (latest) meeting.
class MinutesEntry {
  MinutesEntry(this.item) : when = meetingWhen(item) ?? DateTime.fromMillisecondsSinceEpoch(numOr(item['updatedAt'], 0).toInt());
  final Map<String, dynamic> item;
  final DateTime when;

  String get id => strOf(item['id']);
  String get name => strOf(item['name']).isEmpty ? 'Meeting minutes' : strOf(item['name']);

  /// Whether every word of [query] is in the title or anywhere in the minutes.
  bool matches(String query) {
    final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return true;
    final text = '${item['name']} ${itemTexts(item).join(' ')}'.toLowerCase();
    return words.every(text.contains);
  }
}

/// The minutes in [office], filtered by [query] and sorted by meeting time.
List<MinutesEntry> minutesIn(Map<String, dynamic> office, {String query = '', bool newestFirst = true}) {
  final out = [
    for (final it in officeItems(office))
      if (it['kind'] == ItemKind.minutes.id) MinutesEntry(it),
  ].where((m) => m.matches(query)).toList();
  out.sort((a, b) => newestFirst ? b.when.compareTo(a.when) : a.when.compareTo(b.when));
  return out;
}

/// The Minutes tab: pick an Office, then find its meeting minutes by date or keyword.
class MinutesTab extends StatefulWidget {
  const MinutesTab({super.key});

  @override
  State<MinutesTab> createState() => _MinutesTabState();
}

class _MinutesTabState extends State<MinutesTab> with OfficeTabState {
  static const _orderKey = 'smartoffice-minutes-order';

  @override
  String get officePrefKey => 'smartoffice-minutes-office';

  bool _newestFirst = AppPrefs.get(_orderKey) != 'oldest';
  final _query = TextEditingController();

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
                key: const ValueKey('new-minutes'),
                tooltip: 'New minutes',
                onPressed: () => openOffice(officeId!, create: ItemKind.minutes),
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
              final entries = office == null ? const <MinutesEntry>[] : minutesIn(office, query: _query.text, newestFirst: _newestFirst);
              final total = office == null ? 0 : officeItems(office).where((i) => i['kind'] == ItemKind.minutes.id).length;
              return ListView(
                padding: EdgeInsets.only(bottom: 110 + MediaQuery.paddingOf(context).bottom),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  ScreenHeader(
                    'Minutes',
                    trailing: IconButton(
                      key: const ValueKey('open-ask-nestiy'),
                      tooltip: 'Ask Nestiy about action items',
                      onPressed: () => Get.to(() => const AskTab()),
                      icon: Icon(Icons.auto_awesome, color: AppColors.primary),
                    ),
                  ),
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
                        message: 'Start an Office for your team or project; its meeting minutes show here.',
                        action: FilledButton.icon(
                          onPressed: () => startNewItem(ItemKind.minutes),
                          icon: const Icon(Icons.add),
                          label: const Text('New minutes'),
                        ),
                      ),
                    )
                  else ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                      child: OfficePicker(offices: offices, picked: picked!, onPick: pickOffice, pickerKey: const ValueKey('minutes-office-picker')),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                      child: GlassCard(
                        key: const ValueKey('open-nestiy-record'),
                        radius: 22,
                        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
                        onTap: () => Get.to(() => NestiyRecordPage(officeId: picked.id, officeName: picked.name)),
                        child: Row(
                          children: [
                            const Nestiy(NestiyPose.talking, size: 56),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Nestiy Record', style: heading(16.5)),
                                  const SizedBox(height: 2),
                                  Text('Listen to a meeting and write the minutes, person by person', style: TextStyle(fontSize: 13, color: AppColors.muted)),
                                ],
                              ),
                            ),
                            Icon(Icons.mic_rounded, color: AppColors.primary),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey('minutes-search'),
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
                            key: const ValueKey('minutes-order'),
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
                          pose: NestiyPose.sleeping,
                          title: 'No minutes yet',
                          message: 'Take minutes for your next meeting in ${picked.name}.',
                        ),
                      )
                    else if (entries.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                        child: Text('No minutes match “${_query.text.trim()}”.', style: TextStyle(color: AppColors.muted)),
                      )
                    else ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
                        child: Text(
                          '${entries.length} of $total · ${_newestFirst ? 'newest first' : 'oldest first'}',
                          style: TextStyle(color: AppColors.muted, fontSize: 13),
                        ),
                      ),
                      for (final m in entries)
                        _MinutesCard(
                          m: m,
                          onTap: () => openOffice(picked.id, itemId: m.id, direct: true),
                        ),
                    ],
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

class _MinutesCard extends StatelessWidget {
  const _MinutesCard({required this.m, required this.onTap});
  final MinutesEntry m;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final w = m.when;
    final hasTime = w.hour != 0 || w.minute != 0;
    final meetings = meetingCount(m.item);
    final open = collectMinutes(m.item).tasks.where((t) => !RegExp(r'done|complete|closed', caseSensitive: false).hasMatch(t.status)).length;
    final details = [
      if (hasTime) DateFormat.jm().format(w),
      if (meetings > 1) '$meetings meetings',
      if (open > 0) '$open open action item${open == 1 ? '' : 's'}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      child: GlassCard(
        key: ValueKey('minutes-${m.id}'),
        radius: 22,
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
        child: Row(
          children: [
            SizedBox(
              width: 54,
              child: Column(
                children: [
                  Text(
                    DateFormat('MMM').format(w).toUpperCase(),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary),
                  ),
                  Text('${w.day}', style: heading(22, weight: FontWeight.w900)),
                  Text('${w.year}', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                ],
              ),
            ),
            Container(
              width: 4,
              height: 44,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: AppColors.lavender, borderRadius: BorderRadius.circular(2)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, color: AppColors.deep),
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      details,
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
