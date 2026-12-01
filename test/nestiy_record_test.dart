import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as so;
import 'package:smart_office/app/config.dart';
import 'package:smart_office/app/theme.dart';
import 'package:smart_office/office/minutes_templates.dart';
import 'package:smart_office/office/office_doc.dart';
import 'package:smart_office/office/minutes_share.dart';
import 'package:smart_office/office/page_edits.dart';
import 'package:smart_office/office/page_layout.dart';
import 'package:smart_office/services/minutes_api.dart';
import 'package:smart_office/widgets/report_ai.dart';
import 'package:smart_office/record/nestiy_record_page.dart';
import 'package:smart_office/record/flac_encoder.dart';
import 'package:smart_office/record/record_engine.dart';
import 'package:smart_office/record/record_listener.dart';
import 'package:smart_office/record/transcript_review_page.dart';

import 'screens_test.dart' show loadFonts, shot;

/// Set NESTIY_RECORD_MODELS to a folder with the downloaded models (see RecordModels) to
/// also listen to real speech: two speakers, one after the other, then the first again
/// (NESTIY_RECORD_WAVS: sherpa-onnx's test_wavs; NESTIY_RECORD_LIB: sherpa_onnx_linux's linux/x64).
final _models = Platform.environment['NESTIY_RECORD_MODELS'];
final _wavs = Platform.environment['NESTIY_RECORD_WAVS'];

void main() {
  setUpAll(loadFonts);

  test('Nestiy Record names the AI provider when it asks permission', () {
    expect(AppConfig.aiProvider, isNotEmpty);
  });

  test('unnamed voices become Person 1, Person 2…; names can change', () {
    final n = VoiceNames();
    n.set(1, 'Ann');
    n.set(2, '');
    n.set(3, ' ');
    expect(n.of(1), 'Ann');
    expect(n.of(2), 'Person 1');
    expect(n.of(3), 'Person 2');
    n.set(2, 'Bo');
    expect(n.of(2), 'Bo');
    n.set(3, ''); // skipping again keeps its number
    expect(n.of(3), 'Person 2');
  });

  test('the minutes list the people and what each said, without the conversation', () {
    final said = [
      (speaker: 'Ann', text: 'Let us start with the budget.'),
      (speaker: 'Person 1', text: 'The budget is ready.'),
      (speaker: 'Person 1', text: 'I will send it today.'),
      (speaker: 'Ann', text: 'Thanks.'),
    ];
    final item = createRecordedMinutes('Budget call', DateTime(2026, 11, 22, 10), said, length: const Duration(minutes: 12));
    expect(item['kind'], 'minutes');
    final text = itemPlainText(item);
    expect(text, contains('Ann\t\t\tPresent'));
    expect(text, contains('Person 1\t\t\tPresent'));
    expect(text, contains('What each person said'));
    expect(text, contains('The budget is ready. I will send it today.'));
    expect(text, isNot(contains('Ann: Let us start'))); // no conversation in the minutes
    expect(text, isNot(contains('Conversation')));
    expect(text, contains('Nestiy Record · 12 min'));
  });

  const said2 = [
    (speaker: 'Ann', text: 'The supplier is late again.'),
    (speaker: 'Person 1', text: 'I agree, we should switch from next month.'),
    (speaker: 'Bo', text: 'Agreed. I will get two quotes by Friday.'),
  ];
  final summary = MeetingSummary.fromJson({
    'summary': 'The team discussed supplier delays and agreed to change supplier.',
    'topics': [
      {'title': 'Supplier delays', 'notes': 'Ann highlighted repeated late deliveries. Person 1 and Bo agreed to switch supplier from next month onwards.'},
    ],
    'decisions': [
      {'decision': 'Change supplier from next month', 'agreedBy': 'Ann, Person 1, Bo'},
    ],
    'actions': [
      {'task': 'Get two supplier quotes', 'owner': 'Bo', 'due': '2026-11-27'},
      {'task': '', 'owner': 'x'}, // empty tasks are dropped
    ],
  });
  RecordedSummary rec(MeetingSummary m) => (summary: m.summary, topics: m.topics, decisions: m.decisions, actions: m.actions);

  test('with the AI summary: summary, discussion, decisions and action items, without the conversation', () {
    expect(summary.actions.length, 1);
    final item = createRecordedMinutes('Supplier call', DateTime(2026, 11, 22, 10), said2, summary: rec(summary));
    final text = itemPlainText(item);
    for (final s in ['Summary', 'Discussion', 'Supplier delays', 'Ann highlighted repeated late deliveries', 'Decisions', 'Change supplier from next month']) {
      expect(text, contains(s));
    }
    expect(text, isNot(contains('Full conversation')));
    expect(text, isNot(contains('Person 1: I agree')));
    final data = collectMinutes(item);
    expect(data.attendees.map((a) => a.name), ['Ann', 'Person 1', 'Bo']);
    expect(data.tasks.single.text, 'Get two supplier quotes');
    expect(data.tasks.single.owner, 'Bo');
    expect(data.tasks.single.due, '2026-11-27');
  });

  test('Nestiy Record carries on minutes written by hand', () {
    final item = createMinutesItem('Weekly sync', DateTime(2026, 11, 22, 9), kMinutesTemplates.first);
    final before = itemPages(item).length;
    // someone already wrote Ann in the attendee list
    final attendees = itemPages(item).expand(pageObjects).firstWhere((o) => o['type'] == 'table' && tableCells(o).first.first == 'Name');
    setCell(attendees, 1, 0, 'Ann');
    appendRecorded(item, said2, summary: rec(summary), heading: 'Nestiy Record · 10:00–10:30');
    expect(itemPages(item).length, greaterThanOrEqualTo(before));
    final data = collectMinutes(item);
    expect(data.attendees.map((a) => a.name), ['Ann', 'Person 1', 'Bo']); // added to empty rows, no duplicate
    expect(data.tasks.map((t) => t.text), contains('Get two supplier quotes'));
    final text = itemPlainText(item);
    expect(text, contains('Nestiy Record · 10:00–10:30'));
    expect(text.indexOf('Nestiy Record · 10:00'), greaterThan(text.indexOf('Weekly sync')));
    for (final p in itemPages(item)) {
      for (final o in pageObjects(p)) {
        expect(bboxOf(o).bottom, lessThan(1123 + 1), reason: 'nothing runs off a page');
      }
    }
  });

  test('a long meeting flows over several pages', () {
    final said = [for (var i = 0; i < 400; i++) (speaker: i.isEven ? 'Ann' : 'Bo', text: 'This is sentence number $i of a long discussion.')];
    final item = createRecordedMinutes('Long', DateTime(2026, 11, 22), said);
    expect(itemPages(item).length, greaterThan(3));
    for (final p in itemPages(item)) {
      for (final o in pageObjects(p)) {
        expect(numOr(o['y'], 0), lessThan(1123));
      }
    }
  });

  test('the recording is packed as FLAC in a background isolate, smaller than the raw audio', () async {
    final dir = Directory.systemTemp.createTempSync('nestiy-flac');
    addTearDown(() => dir.deleteSync(recursive: true));
    // 6 seconds of a gliding tone with a little noise, like speech-ish audio
    final n = 6 * 16000;
    final pcm = Int16List(n);
    var seed = 7;
    for (var i = 0; i < n; i++) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      pcm[i] = (8000 * math.sin(i * (0.02 + i / n * 0.05)) + (seed % 200) - 100).round();
    }
    final raw = File('${dir.path}/a.pcm')..writeAsBytesSync(pcm.buffer.asUint8List());
    final r = await encodeRecording(raw.path, '${dir.path}/a.flac');
    final flac = File(r.path).readAsBytesSync();
    expect(String.fromCharCodes(flac.sublist(0, 4)), 'fLaC');
    expect(r.sampleRate, 16000);
    expect(r.seconds, 6);
    expect(flac.length, lessThan(raw.lengthSync()));
    // halving the rate keeps the length right
    expect(halveRate(pcm).length, n ~/ 2);
  });

  test('16-bit audio becomes -1…1', () {
    final b = ByteData(6)
      ..setInt16(0, 0, Endian.little)
      ..setInt16(2, 16384, Endian.little)
      ..setInt16(4, -32768, Endian.little);
    expect(pcm16ToFloat(b.buffer.asUint8List()), [0, 0.5, -1]);
  });

  test('voices are matched by how alike they are', () {
    final book = VoiceBook(threshold: 0.6);
    expect(book.match(Float32List.fromList([1, 0, 0])), (1, true));
    expect(book.match(Float32List.fromList([0.9, 0.1, 0])), (1, false));
    expect(book.match(Float32List.fromList([0, 1, 0])), (2, true));
    expect(book.match(Float32List.fromList([0.1, 0.95, 0.1])), (2, false));
  });

  test('listens to real speech and tells two voices apart', () {
    initRecordBindings(Platform.environment['NESTIY_RECORD_LIB']);
    final a = so.readWave('$_wavs/0.wav').samples, b = so.readWave('$_wavs/1.wav').samples;
    final gap = Float32List(16000);
    final all = Float32List.fromList([...a, ...gap, ...b, ...gap, ...a, ...gap]);
    final e = RecordEngine(RecordModelFiles(_models!));
    final heard = <HeardPhrase>[];
    for (var i = 0; i < all.length; i += 1600) {
      heard.addAll(e.accept(Float32List.sublistView(all, i, i + 1600 > all.length ? all.length : i + 1600)));
    }
    heard.addAll(e.finish());
    e.free();
    expect(heard.map((p) => p.voice), [1, 2, 1]);
    expect(heard.map((p) => p.newVoice), [true, true, false]);
    expect(heard.first.text.toLowerCase(), contains('yellow lamps'));
  }, skip: _models == null || _wavs == null ? 'set NESTIY_RECORD_MODELS and NESTIY_RECORD_WAVS' : false);

  testWidgets('"Who is talking?" takes a name, or Skip keeps Person N', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: const Scaffold()));
    String? answer = 'unset';
    askWhoIsTalking('Good morning everyone, shall we start?', suggestion: 'Person 1').then((v) => answer = v);
    await tester.pumpAndSettle();
    expect(find.text('Who is talking?'), findsOneWidget);
    expect(find.textContaining('Good morning everyone'), findsOneWidget);
    await shot(tester, 'record_who_is_talking');
    await tester.enterText(find.byKey(const ValueKey('who-name')), 'Ann');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(answer, 'Ann');

    askWhoIsTalking('Yes.', suggestion: 'Person 1').then((v) => answer = v);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('who-language')), findsNothing); // asked only once
    await tester.tap(find.text('Skip (Person 1)'));
    await tester.pumpAndSettle();
    expect(answer, isNull);
  });

  testWidgets('while recording: Nestiy listening, the people heard, and no live text', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    int? renamed;
    await tester.pumpWidget(
      GetMaterialApp(
        theme: buildTheme(),
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: ListeningView(paused: false, people: const [(voice: 1, name: 'Ann'), (voice: 2, name: 'Person 1')], onRename: (v) => renamed = v),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Nestiy is listening and recording…'), findsOneWidget);
    expect(find.text('Ann'), findsOneWidget);
    await shot(tester, 'record_listening');
    await tester.tap(find.text('Person 1'));
    expect(renamed, 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('recording starts only after confirming it is allowed in the room and everyone knows', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: buildTheme(),
        debugShowCheckedModeBanner: false,
        home: const Scaffold(body: RecordPrivacyNote()),
      ),
    );
    expect(find.textContaining('only record where recording is allowed'), findsOneWidget);
    bool? go;
    askRecordingAllowed().then((v) => go = v);
    await tester.pumpAndSettle();
    expect(find.text('Before Nestiy Record starts'), findsOneWidget);
    await shot(tester, 'record_allowed');
    // Start is off until both are ticked
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('record-allowed-start'))).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('record-allowed-room')));
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('record-allowed-start'))).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('record-allowed-people')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('record-allowed-start')));
    await tester.pumpAndSettle();
    expect(go, isTrue);

    askRecordingAllowed().then((v) => go = v);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('record-allowed-room')), findsOneWidget); // asked again, unticked
    await tester.tap(find.byKey(const ValueKey('record-allowed-cancel')));
    await tester.pumpAndSettle();
    expect(go, isFalse);
  });

  testWidgets('anyone can report AI content (Google Play AI policy)', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: const Scaffold()));
    reportAiContent(where: 'Meeting minutes: Weekly sync', excerpt: 'Summary: …');
    await tester.pumpAndSettle();
    expect(find.text('Report AI content'), findsOneWidget);
    expect(find.text('Offensive or harmful'), findsOneWidget);
    await tester.tap(find.text('Wrong or misleading'));
    await tester.pumpAndSettle();
    expect(find.text('Report AI content'), findsNothing); // the email opens (or a note says where to write)
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('no answer in 10 seconds: the box closes and the voice is Person N', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: const Scaffold()));
    String? answer = 'unset';
    askWhoIsTalking('Morning all.', suggestion: 'Person 1').then((v) => answer = v);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Saved as Person 1 in 10 s if no one answers'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Saved as Person 1 in 7 s if no one answers'), findsOneWidget);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pumpAndSettle();
    expect(find.text('Who is talking?'), findsNothing);
    expect(answer, isNull); // saved as Person 1

    // typing stops the countdown
    askWhoIsTalking('Hello.', suggestion: 'Person 2').then((v) => answer = v);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const ValueKey('who-name')), 'Bo');
    await tester.pump(const Duration(seconds: 15));
    expect(find.text('Who is talking?'), findsOneWidget);
    expect(find.byKey(const ValueKey('who-countdown')), findsNothing);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(answer, 'Bo');
  });

  testWidgets('the conversation can be corrected before the minutes are written', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: const Scaffold()));
    List<({String speaker, String text})>? out;
    Get.to<List<({String speaker, String text})>>(
      () => const TranscriptReviewPage(
        said: [
          (speaker: 'Person 1', text: 'Tafka watching will be complete by Friday.'),
          (speaker: 'Person 2', text: 'Okay.'),
          (speaker: 'Person 1', text: 'Thanks everyone.'),
        ],
      ),
    )!.then((v) => out = v);
    await tester.pumpAndSettle();
    expect(find.text('Check the conversation'), findsOneWidget);
    await shot(tester, 'record_review');
    // fix a misheard word
    await tester.enterText(find.byKey(const ValueKey('review-text-0')), 'Traffic marking will be complete by Friday.');
    // rename Person 1 everywhere
    await tester.tap(find.byKey(const ValueKey('review-speaker-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-rename')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Ann');
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    // remove the "Okay."
    await tester.tap(find.byKey(const ValueKey('review-remove-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-done')));
    await tester.pumpAndSettle();
    expect(out, [(speaker: 'Ann', text: 'Traffic marking will be complete by Friday.'), (speaker: 'Ann', text: 'Thanks everyone.')]);
  });

  testWidgets('the first box also asks the meeting language, English unless changed', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: const Scaffold()));
    final language = ValueNotifier<String>('English');
    askWhoIsTalking('Selamat pagi semua.', suggestion: 'Person 1', language: language);
    await tester.pumpAndSettle();
    expect(find.text('Meeting language'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    await shot(tester, 'record_language');
    await tester.tap(find.byKey(const ValueKey('who-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Malay').last);
    await tester.pumpAndSettle();
    expect(language.value, 'Malay');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  });
}
