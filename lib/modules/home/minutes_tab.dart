import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../models/user.dart';
import '../../office/minutes_share.dart';
import '../../office/office_doc.dart';
import '../../services/app_prefs.dart';
import '../../services/library.dart';
import '../../services/office_api.dart';
import '../../widgets/fairy.dart';
import 'ask_tab.dart';
import 'nav.dart';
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

class _MinutesTabState extends State<MinutesTab> {
  static const _officeKey = 'smartoffice-minutes-office';
  static const _orderKey = 'smartoffice-minutes-order';

  String? _officeId = AppPrefs.get(_officeKey);
  bool _newestFirst = AppPrefs.get(_orderKey) != 'oldest';
  final _query = TextEditingController();

  /// Offices loaded here because the library only keeps the most recent ones in full.
  final _loaded = <String, Map<String, dynamic>>{};
  String? _loading;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _pick(String id) {
    setState(() => _officeId = id);
    AppPrefs.set(_officeKey, id);
  }

  Future<void> _load(String id) async {
    if (_loading == id) return;
    _loading = id;
    try {
      final o = (await Get.find<OfficeApi>().get(id)).office;
      if (mounted) setState(() => _loaded[id] = o);
    } catch (_) {
      // shown as not loaded; pull to refresh tries again
    } finally {
      _loading = null;
    }
  }

  Future<void> _refresh() async {
    _loaded.clear();
    await Library.instance.reload();
  }

  @override
  Widget build(BuildContext context) {
    final lib = Library.instance;
    return Scaffold(
      floatingActionButton: _officeId == null
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('new-minutes'),
              onPressed: () => openOffice(_officeId!, create: ItemKind.minutes),
              icon: const Icon(Icons.add),
              label: const Text('New minutes'),
            ),
      body: FairyBackdrop(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: Obx(() {
              lib.docs.length;
              final offices = [...?lib.offices.value]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
              final loading = lib.offices.value == null;
              // the remembered Office, or the most recently changed one
              final picked =
                  offices.where((o) => o.id == _officeId).firstOrNull ??
                  ([...offices]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt))).firstOrNull;
              if (picked != null && picked.id != _officeId) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) setState(() => _officeId = picked.id);
                });
              }
              final office = picked == null ? null : lib.docs[picked.id] ?? _loaded[picked.id];
              if (picked != null && office == null) _load(picked.id);
              final entries = office == null ? const <MinutesEntry>[] : minutesIn(office, query: _query.text, newestFirst: _newestFirst);
              final total = office == null ? 0 : officeItems(office).where((i) => i['kind'] == ItemKind.minutes.id).length;
              return ListView(
                padding: const EdgeInsets.only(bottom: 110),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 18, 10, 4),
                    child: Row(
                      children: [
                        Expanded(child: Text('Minutes', style: heading(32, weight: FontWeight.w900))),
                        IconButton(
                          key: const ValueKey('open-ask-nestiy'),
                          tooltip: 'Ask Nestiy about action items',
                          onPressed: () => Get.to(() => const AskTab()),
                          icon: Icon(Icons.auto_awesome, color: AppColors.primary),
                        ),
                      ],
                    ),
                  ),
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
                        action: FilledButton.icon(onPressed: () => startNewItem(ItemKind.minutes), icon: const Icon(Icons.add), label: const Text('New minutes')),
                      ),
                    )
                  else ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                      child: _OfficePicker(offices: offices, picked: picked!, onPick: _pick),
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
                                    : IconButton(
                                        tooltip: 'Clear',
                                        icon: const Icon(Icons.close),
                                        onPressed: () => setState(_query.clear),
                                      ),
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
                      for (final m in entries) _MinutesCard(m: m, onTap: () => openOffice(picked.id, itemId: m.id, direct: true)),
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

/// The Office drop-down at the top of the Minutes tab.
class _OfficePicker extends StatelessWidget {
  const _OfficePicker({required this.offices, required this.picked, required this.onPick});
  final List<OfficeSummary> offices;
  final OfficeSummary picked;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final style = (Theme.of(context).textTheme.bodyLarge ?? const TextStyle()).copyWith(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.deep);
    return Container(
      padding: const EdgeInsets.only(left: 14, right: 8),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.muted.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.business_outlined, color: AppColors.muted, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                key: const ValueKey('minutes-office-picker'),
                value: picked.id,
                isExpanded: true,
                borderRadius: BorderRadius.circular(18),
                dropdownColor: AppColors.card,
                icon: Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.muted),
                style: style,
                onChanged: (v) {
                  if (v != null) onPick(v);
                },
                items: [
                  for (final o in offices)
                    DropdownMenuItem<String>(value: o.id, child: Text(o.name, overflow: TextOverflow.ellipsis, style: style)),
                ],
              ),
            ),
          ),
        ],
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
                  Text(DateFormat('MMM').format(w).toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary)),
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
                  Text(m.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, color: AppColors.deep)),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(details, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: AppColors.muted)),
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
