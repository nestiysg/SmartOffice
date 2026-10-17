import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../api/api_client.dart';
import '../../app/theme.dart';
import '../../office/office_doc.dart';
import '../../services/auth_service.dart';
import '../../services/office_api.dart';
import '../../services/theme_controller.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/fairy.dart';
import '../../widgets/plan_usage.dart';
import '../account/account_page.dart';
import '../office/office_page.dart';

/// "My Offices": everything this account has saved, on the website or in the app.
class OfficesPage extends StatefulWidget {
  const OfficesPage({super.key});

  @override
  State<OfficesPage> createState() => _OfficesPageState();
}

class _OfficesPageState extends State<OfficesPage> {
  final _auth = Get.find<AuthService>();
  final _officeApi = Get.find<OfficeApi>();
  List<OfficeSummary>? _offices;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _officeApi.list();
      _auth.refresh().catchError((_) {}); // usage may have changed on the website
      if (mounted) {
        setState(() {
          _offices = list;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _open(String id) async {
    try {
      final loaded = await BusyOverlay.run(() => _officeApi.get(id), label: 'Opening…');
      await Get.to(() => OfficePage(office: loaded.office, serverUpdatedAt: loaded.serverUpdatedAt));
    } on ApiException catch (e) {
      showMessage(e.message, error: true);
    }
    _load();
  }

  Future<void> _create() async {
    final name = await textInputDialog('New Office', initial: 'My Office', action: 'Create');
    if (name == null) return;
    final office = newOffice(name.isEmpty ? 'My Office' : name);
    await Get.to(() => OfficePage(office: office, serverUpdatedAt: null, isNew: true));
    _load();
  }

  Future<void> _delete(OfficeSummary o) async {
    final ok = await confirmDialog(
      'Delete Office?',
      'Delete "${o.name}" and everything in it? This also removes it from the website and cannot be undone.',
    );
    if (!ok) return;
    try {
      final plan = await _officeApi.delete(o.id);
      _auth.updatePlan(plan);
      showMessage('Office deleted.');
    } on ApiException catch (e) {
      showMessage(e.message, error: true);
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final offices = _offices;
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Offices'),
        backgroundColor: AppColors.skyTop,
        actions: [
          const ThemeButton(),
          IconButton(
            tooltip: 'Account',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () async {
              await Get.to(() => const AccountPage());
              _load();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: const Text('New Office')),
      body: FairyBackdrop(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
            children: [
              Obx(() {
                final u = _auth.user.value;
                if (u == null) return const SizedBox.shrink();
                final first = u.name.trim().split(' ').first;
                return Column(
                  children: [
                    NestiyBubble(
                      text:
                          '${first.isEmpty ? 'Hi there' : 'Hi $first'}! Pick an Office to keep working, or start a new one. Everything stays in sync with the website.',
                    ),
                    const SizedBox(height: 4),
                    if (u.mustChangePassword)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Card(
                          color: AppColors.notice,
                          child: ListTile(
                            leading: Icon(Icons.lock_reset, color: AppColors.amber),
                            title: const Text('Please choose a new password'),
                            subtitle: const Text('Your password was reset by an administrator.'),
                            onTap: () => Get.to(() => const AccountPage()),
                          ),
                        ),
                      ),
                    PlanUsageCard(plan: u.plan, compact: true),
                  ],
                );
              }),
              const SizedBox(height: 16),
              if (_error != null)
                NestiyMessage(
                  pose: NestiyPose.oops,
                  title: 'I can’t reach your Offices',
                  message: _error!,
                  action: OutlinedButton(onPressed: _load, child: const Text('Try again')),
                )
              else if (offices == null)
                const Padding(
                  padding: EdgeInsets.only(top: 48),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (offices.isEmpty)
                const NestiyMessage(
                  pose: NestiyPose.sleeping,
                  title: 'No Offices yet',
                  message:
                      'An Office holds your notes, designs and meeting minutes. '
                      'Tap New Office to start one; it appears on the website too.',
                )
              else
                ...offices.map(
                  (o) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: GlassCard(
                      padding: EdgeInsets.zero,
                      child: ListTile(
                        contentPadding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                        leading: ClayTile(icon: Icons.home_work_rounded, colors: [Color(0xFFF6A79C), AppColors.primaryDeep]),
                        title: Text(o.name, style: heading(17, weight: FontWeight.w800)),
                        subtitle: Text(
                          '${o.itemCount} item${o.itemCount == 1 ? '' : 's'} · ${formatBytes(o.sizeBytes)} · ${DateFormat.yMMMd().format(o.updatedAt)}',
                        ),
                        onTap: () => _open(o.id),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) {
                            if (v == 'delete') _delete(o);
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete Office', style: TextStyle(color: AppColors.danger)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
