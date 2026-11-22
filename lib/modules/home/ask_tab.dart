import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../models/user.dart';
import '../../services/library.dart';
import '../../widgets/airy.dart';
import '../../widgets/fairy.dart';
import '../../widgets/guest_banner.dart';
import '../minutes/ask_nestiy_sheet.dart';
import '../../office/minutes_share.dart';
import 'nav.dart';
import 'new_sheet.dart';

/// Ask Nestiy (opened from the Minutes tab or My Offices): the action items still open in your meeting minutes, each with
/// "Ask Nestiy" for next steps, a draft or research.
class AskTab extends StatelessWidget {
  const AskTab({super.key});

  Future<void> _ask(OpenTask t) async {
    if (!await requireAccount('Ask Nestiy')) return;
    await openOffice(
      t.minutes.officeId,
      itemId: t.minutes.id,
      direct: true,
      then: (session) {
        final item = session.itemById(t.minutes.id);
        if (item == null) return;
        final task = collectMinutes(item).tasks.where((x) => x.key == t.task.key).firstOrNull;
        final ctx = Get.context;
        if (task != null && ctx != null) showAskNestiy(ctx, session: session, itemId: t.minutes.id, task: task);
      },
    );
  }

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
              final tasks = lib.openTasks();
              return ListView(
                padding: const EdgeInsets.only(bottom: 40),
                children: [
                  ScreenHeader(
                    'Ask Nestiy',
                    padding: EdgeInsets.fromLTRB(Navigator.of(context).canPop() ? 6 : 18, 14, 12, 6),
                    // opened from the Minutes tab or a card on My Offices
                    leading: Navigator.of(context).canPop()
                        ? IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.of(context).maybePop())
                        : null,
                  ),
                  FeatureCard(
                    title: 'Stuck on a task? I can help',
                    subtitle: const TextSpan(text: 'Pick an action item: I’ll suggest next steps, draft an email, write a checklist or research the options.'),
                    art: const Nestiy(NestiyPose.idea, size: 96),
                  ),
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (tasks.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 30),
                      child: NestiyMessage(
                        pose: NestiyPose.sleeping,
                        title: 'No open action items',
                        message: 'Action items from your meeting minutes show up here.',
                        action: OutlinedButton.icon(
                          onPressed: () => startNewItem(ItemKind.minutes),
                          icon: const Icon(Icons.add),
                          label: const Text('Start a meeting'),
                        ),
                      ),
                    )
                  else ...[
                    SectionTitle('Open action items', padding: const EdgeInsets.fromLTRB(22, 26, 18, 12)),
                    for (final t in tasks) _TaskCard(t: t, onAsk: () => _ask(t)),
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

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.t, required this.onAsk});
  final OpenTask t;
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) {
    final due = t.due;
    final late = due != null && due.isBefore(DateTime.now().subtract(const Duration(days: 1)));
    final hasReport = savedReport(t.minutes.item, t.task.key) != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      child: GlassCard(
        radius: 22,
        onTap: onAsk,
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            const KindArt(ItemKind.minutes, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.task.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.deep),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (t.task.owner.isNotEmpty) t.task.owner,
                      if (due != null) 'due ${DateFormat('d MMM').format(due)}' else if (t.task.dueText.isNotEmpty) 'due ${t.task.dueText}',
                      t.minutes.name,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: late ? AppColors.danger : AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(18)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome, size: 16, color: AppColors.primaryDeep),
                  const SizedBox(width: 4),
                  Text(
                    hasReport ? 'Report' : 'Ask',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppColors.deep),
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
