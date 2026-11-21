import 'dart:io' show Platform;

import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../data/countries.dart';

/// The phone's country ("SG" from en_SG), to suggest first; null if unknown.
String? deviceCountry() {
  bool known(String? c) => c != null && kCountries.any((k) => k.$1 == c);
  // The phone's region setting (e.g. "SG" for English (Singapore)).
  for (final l in PlatformDispatcher.instance.locales) {
    final c = l.countryCode?.toUpperCase();
    if (known(c)) return c;
  }
  // Fallback: "en_SG", "en-SG", "zh_Hans_SG"…
  final m = RegExp(r'[_\-]([A-Za-z]{2})(?=$|[_\-.@])').allMatches(Platform.localeName).map((m) => m.group(1)!.toUpperCase());
  for (final c in m) {
    if (known(c)) return c;
  }
  return null;
}

/// A searchable list of countries; returns the chosen code.
Future<String?> pickCountry(BuildContext context, {String? current, String title = 'Your country'}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.sheet,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _CountrySheet(current: current, title: title),
  );
}

class _CountrySheet extends StatefulWidget {
  const _CountrySheet({required this.current, required this.title});
  final String? current;
  final String title;

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Widget _tile((String, String) c) => ListTile(
    leading: Text(countryFlag(c.$1), style: const TextStyle(fontSize: 24)),
    title: Text(c.$2),
    trailing: c.$1 == widget.current ? Icon(Icons.check_circle, color: AppColors.success) : null,
    onTap: () => Navigator.of(context).pop(c.$1),
  );

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim().toLowerCase();
    final list = kCountries.where((c) => q.isEmpty || c.$2.toLowerCase().contains(q) || c.$1.toLowerCase() == q).toList();
    final first = {widget.current, deviceCountry()}.whereType<String>().where((c) => c.isNotEmpty).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        builder: (_, scroll) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [Text(widget.title, style: heading(20, weight: FontWeight.w900))],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                key: const ValueKey('country-search'),
                controller: _q,
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Find your country', isDense: true),
                onChanged: (_) => setState(() {}),
              ),
            ),
            Expanded(
              child: ListView(
                controller: scroll,
                children: [
                  if (q.isEmpty)
                    for (final code in first) _tile((code, countryName(code))),
                  if (q.isEmpty && first.isNotEmpty) const Divider(),
                  for (final c in list) _tile(c),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A form field that shows the chosen country and opens [pickCountry].
class CountryField extends StatelessWidget {
  const CountryField({super.key, required this.value, required this.onChanged, this.errorText});
  final String? value;
  final ValueChanged<String> onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final v = value;
    return InkWell(
      key: const ValueKey('country-field'),
      borderRadius: BorderRadius.circular(16),
      onTap: () async {
        final c = await pickCountry(context, current: v);
        if (c != null) onChanged(c);
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: 'Country', errorText: errorText, suffixIcon: const Icon(Icons.expand_more)),
        isEmpty: v == null || v.isEmpty,
        child: v == null || v.isEmpty ? null : Text('${countryFlag(v)}  ${countryName(v)}', style: TextStyle(color: AppColors.ink, fontSize: 16)),
      ),
    );
  }
}
