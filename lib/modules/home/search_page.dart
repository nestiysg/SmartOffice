import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../models/user.dart';
import '../../office/calendar_doc.dart';
import '../../office/office_doc.dart';
import '../../services/library.dart';
import '../../widgets/airy.dart';
import '../../widgets/fairy.dart';
import '../offices/offices_page.dart';
import 'nav.dart';

/// Searches the Offices, notes, minutes, designs and calendar events.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lib = Library.instance;
    final q = _q.text.trim();
    final hits = lib.search(q);
    return Scaffold(
      body: FairyBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
                child: Row(
                  children: [
                    RoundButton(icon: Icons.arrow_back_rounded, tooltip: 'Back', onTap: () => Navigator.of(context).maybePop()),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(26),
                          border: GlassRim(dark: AppColors.dark),
                        ),
                        child: TextField(
                          key: const ValueKey('search-field'),
                          controller: _q,
                          autofocus: true,
                          textInputAction: TextInputAction.search,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: 'Search notes, minutes, events',
                            prefixIcon: const Icon(Icons.search_rounded),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(26),
                              borderSide: BorderSide(color: AppColors.line),
                            ),
                            fillColor: AppColors.card,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: q.isEmpty
                    ? const Center(
                        child: SingleChildScrollView(
                          child: NestiyMessage(
                            pose: NestiyPose.thinking,
                            title: 'What are you looking for?',
                            message: 'I search the names and the words in your notes, meeting minutes and designs, and your calendar events.',
                          ),
                        ),
                      )
                    : hits.isEmpty
                    ? Center(
                        child: SingleChildScrollView(
                          child: NestiyMessage(pose: NestiyPose.oops, title: 'Nothing found', message: 'No Office, item or event mentions “$q”.'),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                        itemCount: hits.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => _hit(hits[i]),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hit(SearchHit h) {
    final item = h.item;
    final ev = h.event;
    Widget leading;
    String title, subtitle;
    VoidCallback onTap;
    if (item == null) {
      leading = ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(width: 48, height: 48, child: NestiyCover(seed: h.officeId)),
      );
      title = h.officeName;
      subtitle = 'Office';
      onTap = () => Get.to(() => const OfficesPage());
    } else {
      final kind = ItemKind.fromId(item['kind'] as String?);
      leading = KindArt(kind, size: 44);
      final id = strOf(item['id']);
      if (ev != null) {
        title = strOf(ev['title']);
        subtitle = '${DateFormat('EEE d MMM y').format(eventStart(ev))} · ${strOf(item['name'])} · ${h.officeName}';
      } else {
        title = strOf(item['name']);
        subtitle = h.snippet.isNotEmpty ? '“${h.snippet}”' : '${kind.label} · ${h.officeName}';
      }
      onTap = () => openOffice(h.officeId, itemId: id, direct: true);
    }
    return GlassCard(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      onTap: onTap,
      child: Row(
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.deep),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
