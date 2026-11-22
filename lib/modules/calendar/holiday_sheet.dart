import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import '../../office/calendar_doc.dart';
import '../../office/office_doc.dart';
import '../../services/auth_service.dart';
import '../../services/holiday_api.dart';
import '../../widgets/fairy.dart';
import '../office/office_session.dart';

/// Public holidays on or off, and for which country. Returns true if something changed.
Future<bool?> showHolidaySheet(BuildContext context, {required OfficeSession session, required String itemId}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.sheet,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _HolidaySheet(session: session, itemId: itemId),
  );
}

class _HolidaySheet extends StatefulWidget {
  const _HolidaySheet({required this.session, required this.itemId});
  final OfficeSession session;
  final String itemId;

  @override
  State<_HolidaySheet> createState() => _HolidaySheetState();
}

class _HolidaySheetState extends State<_HolidaySheet> {
  final _search = TextEditingController();
  List<Country>? _countries;
  String? _error;
  bool _saving = false;
  late bool _enabled;
  String? _country;

  Map<String, dynamic>? get item => widget.session.itemById(widget.itemId);

  @override
  void initState() {
    super.initState();
    final h = holidaySettings(item!);
    // Opening this means they want holidays: start switched on.
    _enabled = h == null || h['enabled'] == true || strOf(h['country']).isEmpty;
    final mine = Get.find<AuthService>().user.value?.country ?? '';
    _country = strOf(h?['country']).isNotEmpty ? strOf(h!['country']) : (mine.isNotEmpty ? mine : HolidayApi.deviceCountry());
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await Get.find<HolidayApi>().countries();
      if (mounted) setState(() => _countries = list);
    } on HolidayException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _save(Country? c) async {
    final it = item;
    if (it == null) return;
    if (!_enabled) {
      setHolidays(it, enabled: false);
      widget.session.changed(item: it);
      Navigator.of(context).pop(true);
      return;
    }
    if (c == null) return;
    setState(() {
      _saving = true;
      _country = c.code;
      _error = null;
    });
    try {
      // This year now, so the holidays show straight away; other years load as you browse.
      final year = DateTime.now().year;
      final days = await Get.find<HolidayApi>().holidays(c.code, year);
      setHolidays(it, enabled: true, country: c.code, countryName: c.name);
      setHolidayYear(it, year, days);
      widget.session.changed(item: it);
      if (mounted) Navigator.of(context).pop(true);
    } on HolidayException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final all = _countries ?? const <Country>[];
    final suggested = all.where((c) => c.code == _country).toList();
    final list = all.where((c) => q.isEmpty || c.name.toLowerCase().contains(q) || c.code.toLowerCase() == q).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        maxChildSize: 0.95,
        builder: (_, scroll) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Row(
                children: [
                  const Nestiy(NestiyPose.celebrate, size: 64),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Public holidays', style: heading(21, weight: FontWeight.w900)),
                        Text('I’ll mark them on your calendar.', style: TextStyle(color: AppColors.muted)),
                      ],
                    ),
                  ),
                  Switch(
                    value: _enabled,
                    onChanged: _saving
                        ? null
                        : (v) {
                            setState(() => _enabled = v);
                            if (!v) _save(null);
                          },
                  ),
                ],
              ),
            ),
            if (_enabled) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                child: TextField(
                  controller: _search,
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Find your country', isDense: true),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Text(_error!, style: TextStyle(color: AppColors.danger)),
                ),
              if (_saving) const LinearProgressIndicator(),
              Expanded(
                child: _countries == null && _error == null
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                        controller: scroll,
                        children: [
                          if (q.isEmpty && suggested.isNotEmpty) ...[
                            _header('Your account’s country'),
                            for (final c in suggested) _tile(c),
                            _header('All countries'),
                          ],
                          for (final c in list) _tile(c),
                        ],
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _header(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
    child: Text(
      t,
      style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700, fontSize: 13),
    ),
  );

  Widget _tile(Country c) => ListTile(
    leading: Text(_flag(c.code), style: const TextStyle(fontSize: 24)),
    title: Text(c.name),
    trailing: c.code == _country && holidaysOn(item!) ? Icon(Icons.check_circle, color: AppColors.success) : null,
    onTap: _saving ? null : () => _save(c),
  );

  /// 🇸🇬 from "SG".
  static String _flag(String code) => code.length == 2 ? String.fromCharCodes(code.toUpperCase().codeUnits.map((u) => 0x1F1E6 + u - 65)) : '🏳️';
}
