import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app/theme.dart';
import '../models/user.dart';
import '../office/office_doc.dart';
import 'fairy.dart';

/// Plan name and how much of each limit is used, like the website's plan strip.
class PlanUsageCard extends StatelessWidget {
  const PlanUsageCard({super.key, required this.plan, this.compact = false});

  final Plan plan;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      for (final kind in ItemKind.limited)
        // calendars show once the website gives them a limit
        if (kind != ItemKind.calendar || plan.limitFor(kind) != null)
          _UsageBar(
            label: kind.plural[0].toUpperCase() + kind.plural.substring(1),
            used: plan.usage[kind.limitKey] ?? 0,
            limit: plan.limitFor(kind),
            format: (n) => '$n',
          ),
      _UsageBar(label: 'Storage', used: plan.usage['bytes'] ?? 0, limit: plan.storageLimitBytes, format: formatBytes),
    ];
    final expiry = plan.expiresAt;
    return GlassCard(
      child: Padding(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  plan.paid ? Icons.workspace_premium_rounded : Icons.auto_awesome_rounded,
                  color: plan.paid ? AppColors.amber : AppColors.lavender,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text('${plan.name} plan', style: heading(16))),
                if (expiry != null) Text('until ${DateFormat.yMMMd().format(expiry)}', style: TextStyle(color: AppColors.muted, fontSize: 13)),
              ],
            ),
            if (plan.expiredPlan != null && plan.expiredPlan!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Your ${plan.expiredPlan} plan has ended. You can still open and edit everything you have.',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ],
            if (!plan.unlimited) ...[
              const SizedBox(height: 12),
              if (compact)
                LayoutBuilder(
                  builder: (context, box) {
                    final w = (box.maxWidth - 16) / 2;
                    return Wrap(
                      spacing: 16,
                      runSpacing: 10,
                      children: rows.map((r) => SizedBox(width: w, child: r)).toList(),
                    );
                  },
                )
              else
                ...rows.expand((r) => [r, const SizedBox(height: 10)]),
            ],
          ],
        ),
      ),
    );
  }
}

class _UsageBar extends StatelessWidget {
  const _UsageBar({required this.label, required this.used, required this.limit, required this.format});

  final String label;
  final int used;
  final int? limit;
  final String Function(int) format;

  @override
  Widget build(BuildContext context) {
    final lim = limit;
    final full = lim != null && used >= lim;
    final frac = lim == null || lim == 0 ? 0.0 : (used / lim).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(label, maxLines: 1, style: TextStyle(fontSize: 13, color: AppColors.ink)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                lim == null ? '${format(used)} · unlimited' : '${format(used)} / ${format(lim)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: TextStyle(fontSize: 13, color: full ? AppColors.danger : AppColors.muted, fontWeight: full ? FontWeight.w600 : FontWeight.w400),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: lim == null ? 0 : frac,
            minHeight: 6,
            backgroundColor: AppColors.soft,
            color: full
                ? AppColors.danger
                : frac > 0.8
                ? AppColors.amber
                : AppColors.blue,
          ),
        ),
      ],
    );
  }
}
