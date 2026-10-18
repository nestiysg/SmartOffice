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
import '../calendar/calendar_page.dart' show HolidayNestiy;
import 'nav.dart';
import 'new_sheet.dart';

/// The Calendar tab: what's coming up in all your calendars, and the calendars themselves.
class CalendarTab extends StatelessWidget {
  const CalendarTab({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = Library.instance;
    return Scaffold(
      body: FairyBackdrop(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: lib.reload,
            child: Obx(() {
              lib.docs.length;
              final loading = lib.offices.value == null;
              final today = DateTime.now();
              final calendars = lib.recent(kind: ItemKind.calendar);
              final coming = lib.upcoming(today, days: 90);
              final next = coming.where((e) => !e.holiday).firstOrNull;
              return ListView(
                padding: const EdgeInsets.only(bottom: 40),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 18, 22, 4),
                    child: Text('Calendar', style: heading(32, weight: FontWeight.w900)),
                  ),
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 80),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (calendars.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: NestiyMessage(
                        pose: NestiyPose.celebrate,
                        title: 'No calendars yet',
                        message: 'Add a calendar to an Office for your events, meeting tasks and your country’s public holidays.',
                        action: FilledButton.icon(
                          onPressed: () => startNewItem(ItemKind.calendar),
                          icon: const Icon(Icons.add),
                          label: const Text('Add a calendar'),
                        ),
                      ),
                    )
                  else ...[
                    if (next != null)
                      FeatureCard(
                        title: '${next.title}\n${dateOnly(next.start) == dateOnly(today) ? 'is today' : 'is coming up'}',
                        subtitle: TextSpan(text: eventWhen(next.event)),
                        art: TearCalendar.until(next.start, today),
                        onTap: () => openOffice(next.calendar.officeId, itemId: next.calendar.id),
                      ),
                    SectionTitle('Coming up', padding: const EdgeInsets.fromLTRB(22, 26, 18, 12)),
                    if (coming.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: Text('Nothing in the next three months.', style: TextStyle(color: AppColors.muted)),
                      )
                    else
                      for (final e in coming.take(25)) _EventCard(e: e),
                    SectionTitle('Your calendars'),
                    TileRow(
                      children: [
                        for (final c in calendars)
                          CoverTile(
                            cover: ItemCover(item: c.item),
                            title: c.name,
                            subtitle: '${itemLine(c.item)} · ${c.officeName}',
                            onTap: () => openOffice(c.officeId, itemId: c.id),
                          ),
                      ],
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

class _EventCard extends StatelessWidget {
  const _EventCard({required this.e});
  final UpcomingEvent e;

  @override
  Widget build(BuildContext context) {
    void open() => openOffice(e.calendar.officeId, itemId: e.calendar.id);
    if (e.holiday) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(colors: [Color(0xFFFFF1DE), Color(0xFFFBE3EE)]),
            boxShadow: cardShadow(),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: open,
            child: Row(
              children: [
                Padding(padding: const EdgeInsets.fromLTRB(8, 6, 6, 0), child: HolidayNestiy(name: e.title, size: 76)),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.title, style: heading(17, color: const Color(0xFF2F3A68))),
                      const SizedBox(height: 3),
                      Text(
                        '${DateFormat('EEE d MMM').format(e.start)} · Public holiday',
                        style: const TextStyle(fontSize: 13, color: Color(0xFF6E7391)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final ev = e.event;
    final color = Color(kEventColors[strOf(ev['color'])] ?? kEventColors['coral']!);
    final loc = strOf(ev['location']);
    final time = ev['allDay'] == true ? 'All day' : '${DateFormat.jm().format(eventStart(ev))} – ${DateFormat.jm().format(eventEnd(ev))}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      child: GlassCard(
        radius: 22,
        onTap: open,
        padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
        child: Row(
          children: [
            SizedBox(
              width: 50,
              child: Column(
                children: [
                  Text(
                    DateFormat('EEE').format(e.start).toUpperCase(),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.muted),
                  ),
                  Text('${e.start.day}', style: heading(22, weight: FontWeight.w900)),
                ],
              ),
            ),
            Container(
              width: 4,
              height: 40,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.deep)),
                  const SizedBox(height: 3),
                  Text(
                    [time, if (loc.isNotEmpty) loc, e.calendar.name].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
