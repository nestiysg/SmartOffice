import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../services/app_prefs.dart';
import '../../services/library.dart';
import '../../services/office_api.dart';

/// The Office drop-down at the top of the Minutes, Notes and Design tabs (like the Calendar
/// tab's calendar picker).
class OfficePicker extends StatelessWidget {
  const OfficePicker({super.key, required this.offices, required this.picked, required this.onPick, this.pickerKey = const ValueKey('office-picker')});
  final List<OfficeSummary> offices;
  final OfficeSummary picked;
  final ValueChanged<String> onPick;
  final Key pickerKey;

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
                key: pickerKey,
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
                    DropdownMenuItem<String>(
                      value: o.id,
                      child: Text(o.name, overflow: TextOverflow.ellipsis, style: style),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The picked Office of a tab, remembered on the phone under [officePrefKey], and the
/// Offices loaded in full for it (the library only keeps the most recent ones in full).
mixin OfficeTabState<T extends StatefulWidget> on State<T> {
  String get officePrefKey;

  late String? officeId = AppPrefs.get(officePrefKey);
  final _loaded = <String, Map<String, dynamic>>{};
  String? _loading;

  void pickOffice(String id) {
    setState(() => officeId = id);
    AppPrefs.set(officePrefKey, id);
  }

  /// The Offices by name, the one picked (or the most recently changed) and its contents
  /// (null while loading). Call inside an Obx.
  ({List<OfficeSummary> offices, OfficeSummary? picked, Map<String, dynamic>? office}) officeState() {
    final lib = Library.instance;
    lib.docs.length;
    final offices = [...?lib.offices.value]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final picked = offices.where((o) => o.id == officeId).firstOrNull ?? ([...offices]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt))).firstOrNull;
    if (picked != null && picked.id != officeId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => officeId = picked.id);
      });
    }
    final office = picked == null ? null : lib.docs[picked.id] ?? _loaded[picked.id];
    if (picked != null && office == null) _load(picked.id);
    return (offices: offices, picked: picked, office: office);
  }

  Future<void> _load(String id) async {
    if (_loading == id) return;
    _loading = id;
    try {
      final o = (await Get.find<OfficeApi>().get(id)).office;
      if (mounted) setState(() => _loaded[id] = o);
    } catch (_) {
      // shown as loading; pull to refresh tries again
    } finally {
      _loading = null;
    }
  }

  Future<void> refreshOffices() async {
    _loaded.clear();
    await Library.instance.reload();
  }
}
