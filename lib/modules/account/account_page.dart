import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/api_client.dart';
import '../../app/config.dart';
import '../../app/theme.dart';
import '../../services/auth_service.dart';
import '../../services/theme_controller.dart';
import '../../widgets/dialogs.dart';
import '../../data/countries.dart';
import '../../widgets/country_picker.dart';
import '../../widgets/fairy.dart';
import '../../widgets/guest_banner.dart';
import '../home/new_sheet.dart' show NewOfficeButton;
import '../offices/offices_page.dart';

/// The account (shared with the website): name, country, password, sign out, delete.
class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  AuthService get _auth => Get.find<AuthService>();

  Future<void> _editName() async {
    final name = await textInputDialog('Your name', initial: _auth.user.value?.name ?? '', maxLength: 40);
    if (name == null) return;
    try {
      await _auth.updateName(name);
    } on ApiException catch (e) {
      showMessage(e.message, error: true);
    }
  }

  Future<void> _changePassword() async {
    final current = TextEditingController(), next = TextEditingController();
    final ok = await Get.dialog<bool>(
      barrierColor: kDialogBarrier,
      AlertDialog(
        title: const Text('Change password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: current,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Current password'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: next,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'New password', helperText: 'At least 6 characters.'),
            ),
            const SizedBox(height: 8),
            Text('You will be signed out on your other devices and on the website.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Get.back(result: false), child: const Text('Cancel')),
          TextButton(onPressed: () => Get.back(result: true), child: const Text('Change')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await BusyOverlay.run(() => _auth.changePassword(current.text, next.text));
      showMessage('Password changed.');
    } on ApiException catch (e) {
      showMessage(e.message, error: true);
    }
  }

  Future<void> _changeCountry() async {
    final c = await pickCountry(Get.context!, current: _auth.user.value?.country);
    if (c == null) return;
    try {
      await BusyOverlay.run(() => _auth.updateCountry(c));
      showMessage('Country saved.');
    } on ApiException catch (e) {
      showMessage(e.message, error: true);
    }
  }

  Widget _guestView() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        const Center(child: Nestiy(NestiyPose.hello, size: 130)),
        Text('You’re a guest', textAlign: TextAlign.center, style: heading(24)),
        const SizedBox(height: 6),
        Text(
          'Everything works, but your work stays on this phone only until you close the app. '
          'Sign in or create an account to keep it safe and use it on the website too.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 18),
        FilledButton(onPressed: signInFromGuest, child: const Text('Sign in or create an account')),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () async {
            if (await confirmDialog('Leave guest mode?', 'What you made as a guest will be deleted.', confirm: 'Leave')) {
              _auth.endGuest();
            }
          },
          child: const Text('Leave guest mode'),
        ),
        const SizedBox(height: 16),
        const _OfficesCard(),
        const SizedBox(height: 16),
        const _AppearanceCard(),
      ],
    );
  }

  Future<void> _deleteAccount() async {
    final confirm = TextEditingController(), password = TextEditingController();
    final ok = await Get.dialog<bool>(
      barrierColor: kDialogBarrier,
      AlertDialog(
        icon: Icon(Icons.warning_amber_rounded, color: AppColors.danger, size: 32),
        title: const Text('Delete your account?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently deletes your Nestiy account and everything saved in it: all Offices, notes, designs, '
                'meeting minutes and trips, here and on the website. It cannot be undone.',
              ),
              const SizedBox(height: 14),
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password', helperText: 'Leave empty if you sign in with Google or Apple.'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirm,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Type DELETE to confirm'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(result: false), child: const Text('Cancel')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => Get.back(result: true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (confirm.text.trim() != 'DELETE') {
      showMessage('Type DELETE to confirm.', error: true);
      return;
    }
    try {
      await BusyOverlay.run(() => _auth.deleteAccount(password: password.text), label: 'Deleting…');
      showMessage('Your account has been deleted.');
    } on ApiException catch (e) {
      showMessage(e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: 18,
        title: Row(
          children: [
            SvgPicture.asset('assets/images/logo.svg', height: 30),
            const SizedBox(width: 10),
            Text('Me', style: heading(22)),
          ],
        ),
        actions: const [NewOfficeButton(), SizedBox(width: 8)],
      ),
      body: FairyBackdrop(
        child: Obx(() {
          final u = _auth.user.value;
          if (u == null) return const SizedBox.shrink();
          if (u.guest) return _guestView();
          return RefreshIndicator(
            onRefresh: () => _auth.refresh().catchError((_) {}),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              children: [
                const Center(child: Nestiy(NestiyPose.wink, size: 130)),
                GestureDetector(
                  onTap: _editName,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(u.name.isEmpty ? 'Add your name' : u.name, style: heading(24), overflow: TextOverflow.ellipsis),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.edit_rounded, size: 18, color: AppColors.muted),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  u.email,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 10),
                Center(
                  child: ActionChip(
                    key: const ValueKey('account-country'),
                    avatar: Text(u.country.isEmpty ? '🌍' : countryFlag(u.country)),
                    label: Text(u.country.isEmpty ? 'Add your country' : countryName(u.country)),
                    onPressed: _changeCountry,
                  ),
                ),
                const SizedBox(height: 16),
                // the app is the free companion of nestiy.com: no plan, usage or buying here
                // (App Store guideline 3.1.3(f)); limits show only when one is reached
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
                  child: Text(
                    'Your Nestiy account works here and on nestiy.com: the same notes, designs and minutes.',
                    style: TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                ),
                const SizedBox(height: 16),
                const _OfficesCard(),
                const SizedBox(height: 16),
                const _AppearanceCard(),
                const SizedBox(height: 16),
                GlassCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(leading: const Icon(Icons.lock_outline), title: const Text('Change password'), onTap: _changePassword),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.privacy_tip_outlined),
                        title: const Text('Privacy policy'),
                        onTap: () => launchUrl(Uri.parse(AppConfig.privacyUrl)),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.mail_outline),
                        title: const Text('Contact support'),
                        subtitle: const Text(AppConfig.supportEmail),
                        onTap: () => launchUrl(Uri(scheme: 'mailto', path: AppConfig.supportEmail, queryParameters: {'subject': 'My Office app'})),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                GlassCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.logout),
                        title: const Text('Sign out'),
                        onTap: () async {
                          if (await confirmDialog(
                            'Sign out?',
                            'You can sign in again with the same account at any time.',
                            confirm: 'Sign out',
                            danger: false,
                          )) {
                            await _auth.logout();
                          }
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(Icons.delete_forever_outlined, color: AppColors.danger),
                        title: Text('Delete account', style: TextStyle(color: AppColors.danger)),
                        onTap: _deleteAccount,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

/// Appearance: follow the phone, or always the light fairy sky / dark twilight theme.
/// "Your Offices": every Office, to open, add or delete one.
class _OfficesCard extends StatelessWidget {
  const _OfficesCard();

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: EdgeInsets.zero,
      child: ListTile(
        key: const ValueKey('open-offices'),
        leading: Icon(Icons.business_outlined, color: AppColors.primary),
        title: const Text('Your Offices'),
        subtitle: const Text('Open, add or delete an Office'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Get.to(() => const OfficesPage()),
      ),
    );
  }
}

class _AppearanceCard extends StatelessWidget {
  const _AppearanceCard();

  @override
  Widget build(BuildContext context) {
    final themes = Get.find<ThemeController>();
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Appearance', style: heading(17)),
          const SizedBox(height: 10),
          Obx(
            () => SegmentedButton<ThemeChoice>(
              segments: const [
                ButtonSegment(value: ThemeChoice.system, icon: Icon(Icons.phone_iphone, size: 18), label: Text('Phone')),
                ButtonSegment(value: ThemeChoice.light, icon: Icon(Icons.light_mode_outlined, size: 18), label: Text('Light')),
                ButtonSegment(value: ThemeChoice.dark, icon: Icon(Icons.dark_mode_outlined, size: 18), label: Text('Dark')),
              ],
              selected: {themes.choice.value},
              showSelectedIcon: false,
              onSelectionChanged: (v) => themes.set(v.first),
            ),
          ),
          const SizedBox(height: 8),
          Text('The same light and dark themes as the Nestiy website.', style: TextStyle(fontSize: 13, color: AppColors.muted)),
        ],
      ),
    );
  }
}
