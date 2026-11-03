import 'dart:async';

import 'package:get/get.dart';

import '../../api/api_client.dart';
import '../../office/office_doc.dart';
import '../../services/auth_service.dart';
import '../../services/office_api.dart';
import '../../services/plan_rules.dart';
import '../../widgets/limit_notice.dart';

enum SaveState { saved, pending, saving, error, conflict }

/// The Office that is open, with autosave to the server (like the website's
/// cloud queue: changes are saved ~1 s after the last edit).
class OfficeSession extends GetxController {
  OfficeSession(this.office, this._serverUpdatedAt, {required this.officeApi, required this.auth});

  final Map<String, dynamic> office;
  final OfficeApi officeApi;
  final AuthService auth;
  int? _serverUpdatedAt;

  final saveState = SaveState.saved.obs;
  final saveMessage = ''.obs;

  /// Bumped after every in-place change so pages repaint.
  final revision = 0.obs;

  /// Fires once per plan-limit or conflict answer, for the UI to explain.
  final problems = StreamController<ApiException>.broadcast();

  Timer? _timer;
  Timer? _retry;
  bool _inflight = false;

  // Every edit bumps _version; _savedVersion is the last one the server has.
  int _version = 0;
  int _savedVersion = 0;

  String get name => strOf(office['name']).isEmpty ? 'My Office' : strOf(office['name']);
  List<Map<String, dynamic>> get items => officeItems(office);
  PlanRules get rules => PlanRules(auth.user.value!.plan, office);
  bool get hasUnsavedChanges => _version != _savedVersion;

  Map<String, dynamic>? itemById(String id) {
    for (final it in items) {
      if (it['id'] == id) return it;
    }
    return null;
  }

  /// Call after changing [office] in place; [item] is the item that changed, if any.
  void changed({Map<String, dynamic>? item}) {
    final now = nowMs();
    if (item != null) item['updatedAt'] = now;
    office['updatedAt'] = now;
    _version++;
    revision.value++;
    if (saveState.value != SaveState.conflict) saveState.value = SaveState.pending;
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1200), save);
  }

  /// Saves now (also used before leaving the Office).
  Future<void> save({bool overwrite = false}) async {
    _timer?.cancel();
    _retry?.cancel();
    if (_inflight) {
      _schedule(); // picked up after the current save
      return;
    }
    if (!overwrite && (!hasUnsavedChanges || saveState.value == SaveState.conflict)) return;
    _inflight = true;
    final sending = _version;
    saveState.value = SaveState.saving;
    try {
      final res = await officeApi.save(office, baseUpdatedAt: overwrite ? null : _serverUpdatedAt);
      _serverUpdatedAt = res.updatedAt;
      _savedVersion = sending;
      auth.updatePlan(res.plan);
      saveMessage.value = '';
      saveState.value = hasUnsavedChanges ? SaveState.pending : SaveState.saved;
      if (hasUnsavedChanges) _schedule();
    } on ApiException catch (e) {
      if (e.isConflict) {
        saveState.value = SaveState.conflict;
        saveMessage.value = e.message;
        problems.add(e);
      } else if (e.isPlanLimit || e.status == 413) {
        saveState.value = SaveState.error;
        // never the server's text: it can mention plans (see widgets/limit_notice.dart)
        final limit = e.isPlanLimit ? AccountLimit.fromError(e, rules) : AccountLimit.storage;
        saveMessage.value = '${limit.message} (Not saved yet.)';
        problems.add(e);
      } else if (e.isUnauthorized) {
        saveState.value = SaveState.error;
        saveMessage.value = 'You have been signed out. Sign in again to keep saving.';
      } else {
        saveState.value = SaveState.error;
        saveMessage.value = '${e.message} Retrying…';
        _retry = Timer(const Duration(seconds: 6), save);
      }
    } finally {
      _inflight = false;
    }
  }

  /// Waits until nothing is waiting to be saved (or [max] passes).
  Future<bool> flush({Duration max = const Duration(seconds: 8)}) async {
    if (saveState.value == SaveState.pending) unawaited(save());
    final end = DateTime.now().add(max);
    while ((_inflight || saveState.value == SaveState.pending || saveState.value == SaveState.saving) && DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    return !hasUnsavedChanges;
  }

  /// Keep this device's version after a conflict (replaces what was saved elsewhere).
  Future<void> keepMine() => save(overwrite: true);

  /// Throw away local changes and load what is saved on the server.
  Future<void> reload() async {
    final fresh = await officeApi.get(strOf(office['id']));
    office
      ..clear()
      ..addAll(fresh.office);
    _serverUpdatedAt = fresh.serverUpdatedAt;
    _savedVersion = _version;
    saveState.value = SaveState.saved;
    saveMessage.value = '';
    revision.value++;
  }

  @override
  void onClose() {
    _timer?.cancel();
    _retry?.cancel();
    problems.close();
    super.onClose();
  }
}
