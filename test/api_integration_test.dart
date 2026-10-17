// End-to-end check against a running copy of the website's PHP API.
//
//   cd <website repo> && NESTIY_SQLITE=/tmp/so.sqlite php -S 127.0.0.1:8099 -t .
//   flutter test test/api_integration_test.dart --dart-define=NESTIY_SITE=http://127.0.0.1:8099
//
// Skipped unless NESTIY_SITE is given.
@TestOn('vm')
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:smart_office/api/api_client.dart';
import 'package:smart_office/app/config.dart';
import 'package:smart_office/models/user.dart';
import 'package:smart_office/modules/office/office_session.dart';
import 'package:smart_office/office/minutes_templates.dart';
import 'package:smart_office/office/office_doc.dart';
import 'package:smart_office/office/page_edits.dart';
import 'package:smart_office/services/auth_service.dart';
import 'package:smart_office/services/office_api.dart';

const _site = String.fromEnvironment('NESTIY_SITE');
// 1x1 green PNG
const _png = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

void main() {
  if (_site.isEmpty) {
    test('API integration', () {}, skip: 'Run with --dart-define=NESTIY_SITE=http://127.0.0.1:8099 (see top of file)');
    return;
  }
  final email = 'app${DateTime.now().millisecondsSinceEpoch}@example.com';
  late ApiClient api;
  late AuthService auth;
  late OfficeApi offices;
  late Map<String, dynamic> office;
  late int savedAt;

  setUpAll(() {
    api = ApiClient();
    auth = AuthService(api);
    offices = OfficeApi(api);
  });

  test('API base comes from NESTIY_SITE', () => expect(AppConfig.apiBase, '$_site/api'));

  test('create an account from the app, with a token instead of a cookie', () async {
    await auth.register(name: 'App Tester', email: email, password: 'secret123', country: 'SG');
    expect(api.token, matches(RegExp(r'^[a-f0-9]{64}$')));
    expect(auth.user.value!.email, email);
    expect(auth.user.value!.name, 'App Tester');
    expect(auth.user.value!.plan.isFree, isTrue);
    expect(auth.user.value!.plan.limits['notes'], 2);
  });

  test('save an Office made in the app and read it back unchanged', () async {
    office = newOffice('Phone Office');
    final items = office['items'] as List;
    final minutes = createMinutesItem('Weekly sync', DateTime(2026, 10, 16, 9, 30), kMinutesTemplates.first);
    final t = pageObjects(itemPages(minutes)[0]).firstWhere((o) => o['type'] == 'table');
    setCell(t, 0, 3, 'Online');
    final note = newItem(ItemKind.note, 'Shopping');
    final page = itemPages(note)[0];
    typeOnLine(page, 'note', 0, 'Milk');
    typeOnLine(page, 'note', 1, List.filled(25, 'long').join(' '));
    placeBlock(note, 0, [newTextBox('note', 'A text box')]);
    placeBlock(note, 0, [newPhoto(_png, 1, 1)]);
    items.addAll([minutes, note, newItem(ItemKind.design, 'Floor plan')]);

    final res = await offices.save(office);
    savedAt = res.updatedAt;
    expect(res.plan!['usage']['notes'], 1);
    expect(res.plan!['usage']['minutes'], 1);
    expect(res.plan!['usage']['designs'], 1);

    final loaded = await offices.get(office['id'] as String);
    expect(loaded.serverUpdatedAt, savedAt);
    // Compare after the same normalisation the app applies on load. Numbers are
    // compared as values: PHP writes 50.0 as 50.
    for (final it in officeItems(loaded.office)) {
      for (final p in itemPages(it)) {
        pageLines(p);
      }
    }
    expect(loaded.office, equals(office));

    final list = await offices.list();
    expect(list.single.name, 'Phone Office');
    expect(list.single.itemCount, 3);
  });

  test('the free plan allows only 2 notes, as on the website', () async {
    await auth.refresh();
    final rules = OfficeSession(office, savedAt, officeApi: offices, auth: auth).rules;
    expect(rules.blockCreate(ItemKind.note), isNull); // 1 of 2
    (office['items'] as List).add(newItem(ItemKind.note, 'second'));
    expect(rules.blockCreate(ItemKind.note), contains('2 of 2'));

    (office['items'] as List).add(newItem(ItemKind.note, 'third'));
    try {
      await offices.save(office, baseUpdatedAt: savedAt);
      fail('third note should be refused');
    } on ApiException catch (e) {
      expect(e.isPlanLimit, isTrue);
      expect(e.status, 402);
    }
    (office['items'] as List).removeLast();
    savedAt = (await offices.save(office, baseUpdatedAt: savedAt)).updatedAt;
  });

  test('a save from another device is not overwritten', () async {
    final elsewhere = jsonDecode(jsonEncode(office)) as Map<String, dynamic>;
    elsewhere['name'] = 'Renamed on the website';
    await offices.save(elsewhere); // the website sends no baseUpdatedAt

    final session = OfficeSession(office, savedAt, officeApi: offices, auth: auth);
    final problems = <ApiException>[];
    session.problems.stream.listen(problems.add);
    office['name'] = 'Renamed on the phone';
    session.changed();
    await session.save();
    await Future<void>.delayed(Duration.zero); // let the problem event arrive
    expect(session.saveState.value, SaveState.conflict);
    expect(problems.single.isConflict, isTrue);

    await session.reload();
    expect(session.name, 'Renamed on the website');
    session.office['name'] = 'Phone wins';
    session.changed();
    expect(await session.flush(), isTrue);
    expect((await offices.get(office['id'] as String)).office['name'], 'Phone wins');
  });

  test('signing out ends the token', () async {
    final token = api.token!;
    await auth.logout();
    expect(auth.signedIn, isFalse);
    api.token = token;
    final me = await api.get('auth', 'me');
    expect(me['user'], isNull);
    api.token = null;
    Get.reset();
  });

  test('the country is required to create an account, and can be changed', () async {
    final a = AuthService(ApiClient());
    expect(
      () => a.api.post('auth', 'register', {'email': 'x$email', 'password': 'secret123'}),
      throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('country'))),
    );
    await a.register(name: '', email: 'c$email', password: 'secret123', country: 'SG');
    expect(a.user.value!.country, 'SG');
    await a.updateCountry('AU');
    expect(a.user.value!.country, 'AU');
    final res = await a.api.post('auth', 'web_link', {'next': 'plans'});
    expect(res['url'], contains('/api/auth.php?action=web_login&code='));
  });

  test('a guest works with the free limits, then signs up and keeps the work', () async {
    Get.reset();
    final guestApi = ApiClient();
    final officeApi = Get.put<OfficeApi>(OfficeApi(guestApi));
    final a = Get.put(AuthService(guestApi));
    await a.continueAsGuest();
    expect(a.isGuest, isTrue);
    expect(a.user.value!.plan.limits['notes'], 2); // from billing.php?action=plans

    final wp = newOffice('Guest office');
    (wp['items'] as List).add(newItem(ItemKind.note, 'Guest note'));
    await officeApi.save(wp);
    expect((await officeApi.list()).single.name, 'Guest office');
    expect(guestApi.token, isNull); // nothing went to the server

    await a.register(name: 'Was a guest', email: 'g$email', password: 'secret123', country: 'SG');
    expect(a.isGuest, isFalse);
    expect(officeApi.guest, isNull);
    final list = await officeApi.list();
    expect(list.map((o) => o.name), ['Guest office']);
    expect(a.user.value!.plan.usage['notes'], 1);
    Get.reset();
  });
}
