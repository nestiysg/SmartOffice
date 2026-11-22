import 'package:get/get.dart';

import '../../api/api_client.dart';
import '../../models/user.dart';
import '../../services/app_prefs.dart';
import '../../services/library.dart';
import '../../services/office_api.dart';
import '../../widgets/dialogs.dart';
import '../office/office_page.dart';
import '../office/office_session.dart';

/// The bottom tabs.
enum HomeTab { calendar, minutes, notes, design, account }

/// Which tab is showing (set by the tab bar and by links like "See the calendar").
/// The app opens on the tab it was closed on (the Calendar the first time).
class ShellController extends GetxController {
  final tab = (HomeTab.values.where((t) => t.name == AppPrefs.get(AppPrefs.lastTabKey)).firstOrNull ?? HomeTab.calendar).obs;

  @override
  void onInit() {
    super.onInit();
    ever(tab, (HomeTab t) => AppPrefs.set(AppPrefs.lastTabKey, t.name));
  }
}

/// Shows [tab] when the tab bar is there; otherwise does nothing and returns false.
bool showTab(HomeTab tab) {
  if (!Get.isRegistered<ShellController>()) return false;
  Get.find<ShellController>().tab.value = tab;
  return true;
}

/// Opens an Office; then optionally an item in it, a new item of [create], or [then].
/// [direct] shows just the item, so Back returns to where it was opened from.
/// [newEventOn] (with a calendar and [direct]) opens a new event on that day instead.
/// [prepare] changes the Office as it is loaded (for example adds recorded minutes).
Future<void> openOffice(
  String id, {
  String? itemId,
  bool direct = false,
  DateTime? newEventOn,
  ItemKind? create,
  void Function(OfficeSession session)? then,
  bool Function(Map<String, dynamic> office)? prepare,
}) async {
  try {
    final loaded = await BusyOverlay.run(() => Get.find<OfficeApi>().get(id), label: 'Opening…');
    // [prepare] can add to the Office before it opens (false: don't open it)
    if (prepare != null && !prepare(loaded.office)) return;
    await Get.to(
      () => OfficePage(
        office: loaded.office,
        serverUpdatedAt: loaded.serverUpdatedAt,
        openItemId: itemId,
        direct: direct && itemId != null,
        newEventOn: newEventOn,
        create: create,
        onOpen: then,
      ),
      routeName: OfficePage.route,
    );
  } on ApiException catch (e) {
    showMessage(e.message, error: true);
  }
  Library.instance.reload();
}
