import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../app/config.dart';
import '../app/theme.dart';
import '../models/user.dart';
import '../api/api_client.dart';
import '../modules/home/nav.dart';
import '../modules/office/office_session.dart';
import '../office/minutes_share.dart' show collectMinutes;
import '../office/minutes_templates.dart';
import '../office/office_doc.dart';
import '../services/app_prefs.dart';
import '../services/auth_service.dart';
import '../services/minutes_api.dart';
import '../services/plan_rules.dart';
import '../widgets/dialogs.dart';
import '../widgets/fairy.dart';
import '../widgets/limit_notice.dart';
import 'record_engine.dart';
import 'record_listener.dart';
import 'record_models.dart';
import 'transcript_review_page.dart';
import '../widgets/glass.dart';

/// A phrase as shown and saved: who said it (their voice) and what was said.
class SaidLine {
  SaidLine(this.voice, this.text, this.at, {this.start = 0});
  final int voice;
  final String text;
  final Duration at;

  /// Seconds into the recording (paused parts left out), to match voices in the AI's transcript.
  final double start;
}

/// The languages offered for a meeting (English first, the default).
const kMeetingLanguages = [
  'English',
  'Malay',
  'Mandarin Chinese',
  'Cantonese',
  'Tamil',
  'Hindi',
  'Indonesian',
  'Thai',
  'Vietnamese',
  'Tagalog',
  'Japanese',
  'Korean',
  'Arabic',
  'French',
  'German',
  'Spanish',
  'Portuguese',
  'Italian',
  'Russian',
  'Dutch',
];

/// The names given to the voices; a voice left unnamed is "Person 1", "Person 2"…
class VoiceNames {
  final _names = <int, String>{};
  var _unnamed = 0;

  bool has(int voice) => _names.containsKey(voice);
  String of(int voice) => _names[voice] ?? 'Person $voice';

  /// Names [voice]; an empty name gives the next "Person N".
  void set(int voice, String name) {
    final n = name.trim();
    if (n.isEmpty) {
      if (_names[voice]?.startsWith('Person ') ?? false) return;
      _names[voice] = 'Person ${++_unnamed}';
    } else {
      _names[voice] = n;
    }
  }
}

/// The lines as minutes: who said what, in order.
List<({String speaker, String text})> saidFor(List<SaidLine> lines, VoiceNames names) => [for (final l in lines) (speaker: names.of(l.voice), text: l.text)];

enum _Stage { checking, needsModels, downloading, ready, recording, saving }

/// Nestiy Record: listens to a meeting on this phone, tells the voices apart, asks
/// "Who is talking?" for each new voice and writes the meeting minutes, person by person.
class NestiyRecordPage extends StatefulWidget {
  /// New minutes in an Office.
  const NestiyRecordPage({super.key, required String this.officeId, required String this.officeName}) : session = null, itemId = null;

  /// Carries on minutes being written: what Nestiy hears is added to them.
  const NestiyRecordPage.addTo({super.key, required OfficeSession this.session, required String this.itemId}) : officeId = null, officeName = null;

  final String? officeId, officeName;
  final OfficeSession? session;
  final String? itemId;

  bool get adding => session != null;

  @override
  State<NestiyRecordPage> createState() => _NestiyRecordPageState();
}

class _NestiyRecordPageState extends State<NestiyRecordPage> {
  _Stage _stage = _Stage.checking;
  RecordModelFiles? _files;
  double _progress = 0;
  String _step = '';
  String? _error;

  RecordListener? _listener;
  StreamSubscription<HeardPhrase>? _sub;
  final _lines = <SaidLine>[];
  final _names = VoiceNames();
  final _asking = <HeardPhrase>[];
  bool _dialogOpen = false;
  bool _paused = false;
  DateTime? _startedAt;
  final _clock = Stopwatch();
  Timer? _tick;
  final _title = TextEditingController();
  final _scroll = ScrollController();

  /// The meeting language, asked once in the first "Who is talking?" box.
  final _language = ValueNotifier<String>('English');
  bool _languageAsked = false;

  /// "Improve accuracy with AI": the recording also goes to the website's AI when recording stops.
  bool _improve = AppPrefs.get(_improveKey) != 'off';
  static const _improveKey = 'smartoffice-record-improve';
  String? _audioPath;

  bool get _canImprove => !Get.find<AuthService>().isGuest;

  @override
  void initState() {
    super.initState();
    final it = widget.session?.itemById(widget.itemId!);
    _title.text = it != null ? strOf(it['name']) : 'Meeting ${DateFormat('d MMM').format(DateTime.now())}';
    RecordModels.ready().then((f) {
      if (!mounted) return;
      setState(() {
        _files = f;
        _stage = f == null ? _Stage.needsModels : _Stage.ready;
      });
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _sub?.cancel();
    _listener?.dispose();
    WakelockPlus.disable();
    _title.dispose();
    _scroll.dispose();
    _language.dispose();
    _deleteAudio();
    super.dispose();
  }

  Future<void> _download() async {
    setState(() {
      _stage = _Stage.downloading;
      _error = null;
    });
    WakelockPlus.enable(); // a locked screen stops the download
    try {
      final f = await RecordModels.download(
        onProgress: (p, step) {
          if (mounted) {
            setState(() {
              _progress = p;
              _step = step;
            });
          }
        },
      );
      if (mounted) {
        setState(() {
          _files = f;
          _stage = _Stage.ready;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _stage = _Stage.needsModels;
          _error = 'The download didn’t finish. Check your connection and try again; it carries on where it stopped.\n($e)';
        });
      }
    } finally {
      if (_stage != _Stage.recording) WakelockPlus.disable();
    }
  }

  void _deleteAudio() {
    final p = _audioPath;
    if (p == null) return;
    for (final f in [File(p), File('$p.flac')]) {
      try {
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
  }

  static const _aiConsentKey = 'smartoffice-record-ai-consent';

  /// Whether the person allowed Nestiy Record to use the AI (asked once, App Store guideline 5.1.2(i)).
  bool get _aiAllowed => AppPrefs.get(_aiConsentKey) == 'yes';

  /// Asks once before anything from a meeting goes to the AI. "Keep it on this phone" turns
  /// Improve accuracy off and saves the phone's own transcript, without AI minutes.
  Future<void> _askAiConsent() async {
    if (!_canImprove || AppPrefs.get(_aiConsentKey) != null) return;
    final ok = await Get.dialog<bool>(
      barrierDismissible: false,
      barrierColor: kDialogBarrier,
      AlertDialog(
        key: const ValueKey('record-ai-consent'),
        icon: const Nestiy(NestiyPose.idea, size: 80),
        title: const Text('Write the minutes with AI?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'When you stop, Nestiy sends the meeting to nestiy.com and our AI provider, ${AppConfig.aiProvider}: '
              '${_improve ? 'the recording, for an accurate transcript, and ' : ''}the written conversation with the speakers’ names, '
              'to write the minutes and action items. They are used only for this and aren’t kept.\n\n'
              'Or keep everything on this phone: you get the phone’s own transcript, without AI minutes.',
            ),
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => launchUrl(Uri.parse(AppConfig.privacyUrl)),
              child: const Text('Privacy policy'),
            ),
          ],
        ),
        actions: [
          TextButton(key: const ValueKey('record-ai-no'), onPressed: () => Get.back(result: false), child: const Text('Keep it on this phone')),
          TextButton(key: const ValueKey('record-ai-yes'), onPressed: () => Get.back(result: true), child: const Text('Allow')),
        ],
      ),
    );
    AppPrefs.set(_aiConsentKey, ok == true ? 'yes' : 'no');
    if (ok != true && mounted) {
      setState(() => _improve = false);
      AppPrefs.set(_improveKey, 'off');
    }
  }

  Future<void> _start() async {
    // every meeting: the person confirms recording is allowed here and everyone knows
    if (!await askRecordingAllowed()) return;
    await _askAiConsent();
    if (!mounted) return;
    _deleteAudio();
    _audioPath = _improve && _canImprove && _aiAllowed
        ? '${(await getTemporaryDirectory()).path}/nestiy-record-${DateTime.now().millisecondsSinceEpoch}.pcm'
        : null;
    final l = RecordListener(_files!, audioPath: _audioPath);
    if (!await l.hasPermission()) {
      await l.dispose();
      if (Platform.isIOS) {
        final open = await confirmDialog(
          'Microphone is off',
          'Nestiy Record needs the microphone to listen to the meeting. Turn it on for My Office in Settings.',
          confirm: 'Open Settings',
          danger: false,
        );
        if (open) await launchUrl(Uri.parse('app-settings:'));
      } else {
        showMessage('Nestiy Record needs the microphone. Allow it for My Office in Settings → Apps → My Office → Permissions.', error: true);
      }
      return;
    }
    try {
      await BusyOverlay.run(l.start, label: 'Getting ready to listen…');
    } catch (e) {
      await l.dispose();
      showMessage('Nestiy Record could not start listening. Please try again.', error: true);
      return;
    }
    _listener = l;
    _sub = l.phrases.listen(_heard, onError: (_) => showMessage('Nestiy Record stopped listening.', error: true));
    _startedAt = DateTime.now();
    _clock
      ..reset()
      ..start();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    WakelockPlus.enable();
    setState(() => _stage = _Stage.recording);
  }

  void _heard(HeardPhrase p) {
    if (!mounted) return;
    setState(() => _lines.add(SaidLine(p.voice, p.text, _clock.elapsed, start: p.start)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
    if (!_names.has(p.voice) && !_asking.any((a) => a.voice == p.voice)) {
      _asking.add(p);
      _askNext();
    }
  }

  /// "Who is talking?" for each new voice, one at a time.
  Future<void> _askNext() async {
    if (_dialogOpen || _asking.isEmpty || !mounted) return;
    _dialogOpen = true;
    final p = _asking.first;
    // the meeting language is asked once, in the first box (English unless changed)
    final askLanguage = !_languageAsked;
    _languageAsked = true;
    final name = await askWhoIsTalking(p.text, suggestion: 'Person ${_unnamedNext()}', language: askLanguage ? _language : null);
    _names.set(p.voice, name ?? '');
    _asking.removeAt(0);
    _dialogOpen = false;
    if (mounted) setState(() {});
    _askNext();
  }

  int _unnamedNext() => _names._unnamed + 1;

  Future<void> _rename(int voice) async {
    final name = await textInputDialog('Who is this?', initial: _names.of(voice), action: 'Save');
    if (name == null) return;
    setState(() => _names.set(voice, name));
  }

  Future<void> _togglePause() async {
    final l = _listener;
    if (l == null) return;
    if (_paused) {
      await l.resume();
      _clock.start();
    } else {
      await l.pause();
      _clock.stop();
    }
    setState(() => _paused = !_paused);
  }

  Future<void> _stop() async {
    final l = _listener;
    if (l == null) return;
    setState(() => _stage = _Stage.saving);
    _clock.stop();
    _tick?.cancel();
    await BusyOverlay.run(l.stop, label: 'Writing the last words…');
    await _sub?.cancel();
    _listener = null;
    WakelockPlus.disable();
    // anyone still unnamed gets a "Person N"
    while (_dialogOpen) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    for (final line in _lines) {
      if (!_names.has(line.voice)) _names.set(line.voice, '');
    }
    if (_lines.isEmpty) {
      showMessage('Nestiy didn’t hear anyone speak, so there is nothing to save.');
      if (mounted) setState(() => _stage = _Stage.ready);
      return;
    }
    await _save();
  }

  /// Tells why an AI step didn't work and waits for OK, so the reason can be read (and sent to us).
  Future<void> _notice(String title, String message) => Get.dialog<void>(
    barrierColor: kDialogBarrier,
    AlertDialog(
      key: const ValueKey('record-ai-notice'),
      icon: const Nestiy(NestiyPose.oops, size: 90),
      title: Text(title, textAlign: TextAlign.center),
      content: Text(message),
      actions: [TextButton(onPressed: () => Get.back(), child: const Text('OK'))],
    ),
  );

  /// "Improve accuracy with AI": the recording goes to the website, where Gemini writes an
  /// accurate transcript with the names given here. Null when it can't: then the phone's
  /// own transcript is used.
  Future<List<({String speaker, String text})>?> _transcribe(String title) async {
    final path = _audioPath;
    if (path == null || !_canImprove || !_aiAllowed || !File(path).existsSync() || File(path).lengthSync() < 3 * kRecordSampleRate * 2) return null;
    final api = Get.find<MinutesApi>();
    final status = ValueNotifier<String>('');
    try {
      final caps = await api.capabilities();
      if (!caps.transcribe) return null;
      final enc = await BusyOverlay.run(() => encodeRecording(path, '$path.flac'), label: 'Preparing the recording…');
      final bytes = await File(enc.path).readAsBytes();
      final up = await BusyOverlay.run(
        () => api.uploadAudio(bytes, onProgress: (sent, total) => status.value = 'Sending the recording… ${(100 * sent / total).round()}%'),
        label: 'Sending the recording…',
        status: status,
      );
      final first = <int, double>{};
      for (final l in _lines) {
        first.putIfAbsent(l.voice, () => l.start);
      }
      String mmss(double s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s.toInt() % 60).toString().padLeft(2, '0')}';
      final res = await BusyOverlay.run(
        () => api.transcribe(
          upload: up.id,
          parts: up.parts,
          mime: 'audio/flac',
          durationSec: enc.seconds,
          language: _language.value,
          speakers: [for (final e in first.entries) (name: _names.of(e.key), firstAt: e.value)],
          hint: [for (final l in _lines) '[${mmss(l.start)}] ${_names.of(l.voice)}: ${l.text}'].join('\n'),
          title: title,
          meetingDate: DateFormat('EEE, d MMMM y').format(_startedAt ?? DateTime.now()),
        ),
        label: 'Nestiy is listening to the recording…',
      );
      if (res.lines.isEmpty) return null;
      return [for (final l in res.lines) (speaker: l.speaker, text: l.text)];
    } on ApiException catch (e) {
      // never the server's own text: it can mention plans (see widgets/limit_notice.dart)
      if (!e.isOutdatedServer) {
        await _notice('The phone’s own transcript is used', 'Nestiy couldn’t make the accurate transcript: ${aiFailureReason(e)}.');
      }
      return null;
    } catch (e) {
      await _notice('The phone’s own transcript is used', 'Nestiy couldn’t make the accurate transcript: ${aiFailureReason(e)}.');
      return null;
    } finally {
      status.dispose();
      _deleteAudio();
    }
  }

  /// The website's AI writes professional minutes from the conversation (text only); null
  /// when it can't (a guest, an older website, no connection): then the conversation is kept as is.
  Future<RecordedSummary?> _summarise(String title, List<({String speaker, String text})> said, {String earlier = ''}) async {
    if (!Get.isRegistered<MinutesApi>() || Get.find<AuthService>().isGuest || !_aiAllowed) return null;
    if (said.fold<int>(0, (n, l) => n + l.text.length) < 20) return null; // too little to summarise
    try {
      // the website says whether its AI can write minutes (an older website doesn't say: then just try)
      final caps = await Get.find<MinutesApi>().capabilities();
      if (!caps.summary && caps.support == false && caps.transcribe == false && caps.email == false) {
        // nothing reported at all: an older website; carry on and let it answer
      } else if (!caps.summary) {
        await _notice('The conversation is saved as it was said', 'Writing minutes with AI isn’t switched on at nestiy.com yet.');
        return null;
      }
    } catch (_) {
      // can't tell: try anyway
    }
    try {
      final s = await BusyOverlay.run(
        () => Get.find<MinutesApi>().summarise(
          title: title,
          meetingDate: DateFormat('EEE, d MMMM y').format(_startedAt ?? DateTime.now()),
          attendees: peopleIn(said),
          transcript: [for (final l in said) '${l.speaker}: ${l.text}'].join('\n'),
          earlier: earlier,
          language: _language.value,
        ),
        label: 'Nestiy is writing the minutes…',
      );
      if (s.isEmpty) return null;
      return (summary: s.summary, topics: s.topics, decisions: s.decisions, actions: s.actions);
    } on ApiException catch (e) {
      // never the server's own text: it can mention plans (see widgets/limit_notice.dart)
      if (!e.isOutdatedServer) {
        await _notice('The conversation is saved as it was said', 'Nestiy couldn’t write the summary: ${aiFailureReason(e)}.');
      }
      return null;
    } catch (e) {
      await _notice('The conversation is saved as it was said', 'Nestiy couldn’t write the summary: ${aiFailureReason(e)}.');
      return null;
    }
  }

  /// "Check the conversation first?" at the end of the meeting: only a yes shows it.
  Future<bool> _wantsToCheck(bool aiWrites) async {
    final r = await Get.dialog<bool>(
      barrierDismissible: false,
      barrierColor: kDialogBarrier,
      AlertDialog(
        key: const ValueKey('record-check-question'),
        icon: const Nestiy(NestiyPose.working, size: 84),
        title: const Text('Meeting recorded'),
        content: Text(
          aiWrites
              ? 'Nestiy can write the minutes now. Would you like to check and correct the conversation first?'
              : 'Would you like to check and correct the conversation before it’s saved?',
        ),
        actions: [
          TextButton(key: const ValueKey('record-check-yes'), onPressed: () => Get.back(result: true), child: const Text('Check first')),
          FilledButton(
            key: const ValueKey('record-check-no'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Get.back(result: false),
            child: Text(aiWrites ? 'Write the minutes' : 'Save'),
          ),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _save() async {
    final s = widget.session;
    final title = s != null ? strOf(s.itemById(widget.itemId!)?['name']) : _title.text.trim();
    final heard = await _transcribe(title) ?? saidFor(_lines, _names);
    // the conversation is shown only if the person asks to check it; otherwise straight on
    final aiWrites = !Get.find<AuthService>().isGuest && _aiAllowed;
    var said = heard;
    if (await _wantsToCheck(aiWrites)) {
      final reviewed = await Get.to<List<({String speaker, String text})>>(() => TranscriptReviewPage(said: heard, aiWrites: aiWrites));
      if (reviewed != null && reviewed.isNotEmpty) said = reviewed;
    }
    if (s != null) {
      final item = s.itemById(widget.itemId!);
      if (item == null) return;
      final earlier = collectMinutes(item).context;
      final summary = await _summarise(strOf(item['name']), said, earlier: earlier);
      final from = _startedAt ?? DateTime.now();
      final heading = 'Nestiy Record · ${DateFormat.jm().format(from)}–${DateFormat.jm().format(DateTime.now())}';
      appendRecorded(item, said, summary: summary, heading: heading);
      s.changed(item: item);
      Get.back(result: true);
      showMessage(summary != null ? 'Nestiy added the minutes and action items.' : 'Nestiy added the conversation to the minutes.');
      return;
    }
    final name = _title.text.trim().isEmpty ? 'Recorded meeting' : _title.text.trim();
    final summary = await _summarise(name, said);
    final item = createRecordedMinutes(name, _startedAt ?? DateTime.now(), said, length: _clock.elapsed, summary: summary);
    final id = strOf(item['id']);
    final auth = Get.find<AuthService>();
    Get.back(); // this page
    await openOffice(
      widget.officeId!,
      itemId: id,
      direct: true,
      prepare: (office) {
        final user = auth.user.value;
        if (user != null && !PlanRules(user.plan, office).canCreate(ItemKind.minutes)) {
          showLimitNotice(AccountLimit.forKind(ItemKind.minutes));
          return false;
        }
        (office['items'] as List).add(item);
        return true;
      },
      then: (session) => session.changed(item: session.itemById(id)),
    );
  }

  Future<bool> _confirmLeave() async {
    if (_stage != _Stage.recording) return true;
    return confirmDialog('Stop without saving?', 'What Nestiy has written so far will be lost.', confirm: 'Discard');
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _stage != _Stage.recording && _stage != _Stage.saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _stage == _Stage.saving) return;
        if (await _confirmLeave()) {
          await _listener?.dispose();
          _listener = null;
          setState(() => _stage = _Stage.ready);
          Get.back();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Nestiy Record')),
        body: FairyBackdrop(sparkles: false, child: SafeArea(top: false, child: _body())),
      ),
    );
  }

  Widget _body() {
    switch (_stage) {
      case _Stage.checking:
        return const Center(child: CircularProgressIndicator());
      case _Stage.needsModels:
      case _Stage.downloading:
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          children: [
            const Center(child: Nestiy(NestiyPose.talking, size: 150)),
            const SizedBox(height: 12),
            Text('Nestiy Record', textAlign: TextAlign.center, style: heading(24)),
            const SizedBox(height: 10),
            Text(
              'Nestiy listens to your meeting, tells the voices apart and writes professional minutes with action items. '
              'Listening happens on this phone; no recording is sent anywhere.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 22),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('One-time setup', style: heading(17)),
                  const SizedBox(height: 6),
                  Text(
                    'Nestiy first downloads its listening skills, about ${RecordModels.downloadMb} MB. Wi-Fi is best.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 14),
                  if (_stage == _Stage.downloading) ...[
                    GlassProgress(value: _progress, key: const ValueKey('record-progress')),
                    const SizedBox(height: 8),
                    Text('$_step… ${(_progress * 100).round()}%', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                    const SizedBox(height: 4),
                    Text('Keep My Office open until it’s ready.', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                  ] else
                    FilledButton.icon(
                      key: const ValueKey('record-download'),
                      onPressed: _download,
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('Download and start'),
                    ),
                  if (_error != null) ...[const SizedBox(height: 10), Text(_error!, style: TextStyle(color: AppColors.danger))],
                ],
              ),
            ),
          ],
        );
      case _Stage.ready:
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          children: [
            const Center(child: Nestiy(NestiyPose.hello, size: 140)),
            const SizedBox(height: 12),
            Text('Ready to listen', textAlign: TextAlign.center, style: heading(22)),
            const SizedBox(height: 6),
            Text(
              'Put the phone in the middle of the table. When someone new speaks, Nestiy asks who is talking. '
              'When you stop, Nestiy’s AI on nestiy.com writes the minutes.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 14),
            const RecordPrivacyNote(),
            const SizedBox(height: 20),
            if (widget.adding)
              Text(
                'What Nestiy hears is added to “${_title.text}”: the summary, decisions and action items, then the conversation.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.deep, height: 1.4),
              )
            else
              TextField(
                key: const ValueKey('record-title'),
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: 'Meeting name', helperText: 'Saved to ${widget.officeName}'),
              ),
            if (_canImprove) ...[
              const SizedBox(height: 12),
              SwitchListTile(
                key: const ValueKey('record-improve'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Improve accuracy with AI'),
                subtitle: const Text('When you stop, the recording goes to nestiy.com for an accurate transcript. It isn’t kept.'),
                value: _improve,
                onChanged: (v) {
                  setState(() => _improve = v);
                  AppPrefs.set(_improveKey, v ? 'on' : 'off');
                  if (v && AppPrefs.get(_aiConsentKey) == 'no') AppPrefs.set(_aiConsentKey, null); // ask again
                },
              ),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const ValueKey('record-start'),
              onPressed: _start,
              icon: const Icon(Icons.mic_rounded),
              label: const Text('Start listening'),
            ),
          ],
        );
      case _Stage.recording:
      case _Stage.saving:
        final t = _clock.elapsed;
        final time = '${t.inHours > 0 ? '${t.inHours}:' : ''}${(t.inMinutes % 60).toString().padLeft(2, '0')}:${(t.inSeconds % 60).toString().padLeft(2, '0')}';
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  Icon(_paused ? Icons.pause_circle : Icons.fiber_manual_record, color: _paused ? AppColors.muted : AppColors.danger),
                  const SizedBox(width: 8),
                  Text(_paused ? 'Paused · $time' : 'Listening · $time', key: const ValueKey('record-clock'), style: heading(16)),
                  const Spacer(),
                  Text('${_lines.map((l) => l.voice).toSet().length} voices', style: TextStyle(color: AppColors.muted)),
                ],
              ),
            ),
            ValueListenableBuilder<String>(
              valueListenable: _language,
              builder: (_, lang, _) => lang == 'English'
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      child: Text(
                        'Meeting in $lang: the live text here is English only. ${_improve && _canImprove ? 'Nestiy writes the minutes in $lang after the meeting.' : 'Turn on “Improve accuracy with AI” for minutes in $lang.'}',
                        key: const ValueKey('record-language-note'),
                        style: TextStyle(color: AppColors.muted, fontSize: 13),
                      ),
                    ),
            ),
            // no live text while recording: Nestiy listening, and who has spoken so far
            Expanded(
              child: ListeningView(
                paused: _paused,
                people: [for (final v in _lines.map((l) => l.voice).toSet()) (voice: v, name: _names.has(v) ? _names.of(v) : 'New voice…')],
                onRename: _rename,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('record-pause'),
                      onPressed: _stage == _Stage.saving ? null : _togglePause,
                      icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                      label: Text(_paused ? 'Resume' : 'Pause'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      key: const ValueKey('record-stop'),
                      onPressed: _stage == _Stage.saving ? null : _stop,
                      icon: const Icon(Icons.stop_rounded),
                      label: const Text('Stop & write minutes'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
    }
  }
}

/// Why the website's AI step failed, in words safe to show: the website's own message for AI
/// problems (it hides set-up details from people who aren't admins), never for account limits
/// (those can mention plans; see widgets/limit_notice.dart).
String aiFailureReason(Object e) {
  if (e is ApiException) {
    if (e.code == 'timeout') return 'the website took too long to answer';
    if (e.offline) return e.status > 0 ? 'the website didn’t answer properly (error ${e.status})' : 'no connection to nestiy.com';
    if (e.isPlanLimit || e.status == 402) return 'an account limit was reached';
    if (e.isUnauthorized) return 'you were signed out';
    if (e.message.trim().isNotEmpty) return e.message.trim().replaceAll(RegExp(r'[.\s]+$'), '');
    return 'error ${e.status}';
  }
  return e.toString().split('\n').first;
}

/// The "Who is talking?" box for a new voice. Returns the name typed, or null (Skip, or no
/// answer within [timeout]), which saves the voice as [suggestion] ("Person 1"). Typing or
/// changing the language stops the countdown. With [language], the box also asks once for
/// the meeting language (English unless changed here).
Future<String?> askWhoIsTalking(String heard, {required String suggestion, ValueNotifier<String>? language, Duration timeout = const Duration(seconds: 10)}) {
  return Get.dialog<String>(
    barrierDismissible: false,
    barrierColor: kDialogBarrier,
    _WhoIsTalking(heard: heard, suggestion: suggestion, language: language, timeout: timeout),
  );
}

class _WhoIsTalking extends StatefulWidget {
  const _WhoIsTalking({required this.heard, required this.suggestion, required this.language, required this.timeout});
  final String heard, suggestion;
  final ValueNotifier<String>? language;
  final Duration timeout;

  @override
  State<_WhoIsTalking> createState() => _WhoIsTalkingState();
}

class _WhoIsTalkingState extends State<_WhoIsTalking> {
  final _ctrl = TextEditingController();
  Timer? _timer;
  late int _left = widget.timeout.inSeconds;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) _close(null);
    });
  }

  /// Someone is answering: no more countdown.
  void _stopCountdown() {
    if (_timer == null) return;
    _timer?.cancel();
    setState(() => _timer = null);
  }

  void _close(String? name) {
    _timer?.cancel();
    _timer = null;
    if (mounted) Navigator.of(context).pop(name == null || name.trim().isEmpty ? null : name.trim());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = widget.language;
    final heard = widget.heard;
    final counting = _timer != null;
    return AlertDialog(
      key: const ValueKey('who-is-talking'),
      icon: const Nestiy(NestiyPose.talking, size: 90),
      title: const Text('Who is talking?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('A new voice said: “${heard.length > 90 ? '${heard.substring(0, 90)}…' : heard}”', style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('who-name'),
              controller: _ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(hintText: widget.suggestion),
              onChanged: (_) => _stopCountdown(),
              onTap: _stopCountdown,
              onSubmitted: _close,
            ),
            if (language != null) ...[
              const SizedBox(height: 14),
              ValueListenableBuilder<String>(
                valueListenable: language,
                builder: (context, lang, _) => DropdownButtonFormField<String>(
                  key: const ValueKey('who-language'),
                  initialValue: lang,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Meeting language'),
                  items: [for (final l in kMeetingLanguages) DropdownMenuItem(value: l, child: Text(l))],
                  onTap: _stopCountdown,
                  onChanged: (v) {
                    _stopCountdown();
                    if (v != null) language.value = v;
                  },
                ),
              ),
            ],
            if (counting) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(key: const ValueKey('who-countdown'), value: _left / widget.timeout.inSeconds, minHeight: 5),
              ),
              const SizedBox(height: 6),
              Text(
                'Saved as ${widget.suggestion} in $_left s if no one answers',
                key: const ValueKey('who-countdown-text'),
                style: TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => _close(null), child: Text('Skip (${widget.suggestion})')),
        TextButton(onPressed: () => _close(_ctrl.text), child: const Text('Save')),
      ],
    );
  }
}

/// While recording: Nestiy listening, with soft rings that pulse (still when paused), and
/// the people heard so far (tap one to rename). No live text.
class ListeningView extends StatefulWidget {
  const ListeningView({super.key, required this.paused, required this.people, required this.onRename});
  final bool paused;
  final List<({int voice, String name})> people;
  final ValueChanged<int> onRename;

  @override
  State<ListeningView> createState() => _ListeningViewState();
}

class _ListeningViewState extends State<ListeningView> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void initState() {
    super.initState();
    if (!widget.paused) _pulse.repeat();
  }

  @override
  void didUpdateWidget(ListeningView old) {
    super.didUpdateWidget(old);
    if (widget.paused) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('record-listening'),
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 260,
          height: 260,
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (_, child) => Stack(
              alignment: Alignment.center,
              children: [
                for (final offset in const [0.0, 0.33, 0.66])
                  Builder(
                    builder: (_) {
                      final t = widget.paused ? 0.0 : (_pulse.value + offset) % 1.0;
                      return Container(
                        width: 140 + 120 * t,
                        height: 140 + 120 * t,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFF2EE6F0).withValues(alpha: widget.paused ? 0.15 : (1 - t) * 0.55), width: 3),
                        ),
                      );
                    },
                  ),
                child!,
              ],
            ),
            child: Nestiy(widget.paused ? NestiyPose.sleeping : NestiyPose.talking, size: 150),
          ),
        ),
        const SizedBox(height: 10),
        Text(widget.paused ? 'Paused' : 'Nestiy is listening and recording…', style: heading(18), textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Text(
            'Keep the phone near the people talking. Tap Stop when the meeting ends.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
        ),
        if (widget.people.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final p in widget.people)
                ActionChip(
                  key: ValueKey('record-person-${p.voice}'),
                  avatar: Icon(Icons.record_voice_over_outlined, size: 16, color: AppColors.primary),
                  label: Text(p.name),
                  onPressed: () => widget.onRename(p.voice),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// The privacy note on Nestiy Record's start screen.
class RecordPrivacyNote extends StatelessWidget {
  const RecordPrivacyNote({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('record-privacy-note'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: AppColors.notice, borderRadius: BorderRadius.circular(16)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.privacy_tip_outlined, color: AppColors.amber, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Privacy: only record where recording is allowed, and tell everyone in the room before you start. '
              'Some places need everyone’s consent to record a conversation.',
              style: TextStyle(color: AppColors.deep, fontSize: 13.5, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Before every recording: the person confirms that recording is allowed in this room and that
/// everyone present knows Nestiy Record is listening. Start stays off until both are ticked.
/// Returns true to go ahead.
Future<bool> askRecordingAllowed() async {
  var allowed = false, told = false;
  final ok = await Get.dialog<bool>(
    barrierDismissible: false,
    barrierColor: kDialogBarrier,
    StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        key: const ValueKey('record-allowed'),
        icon: Icon(Icons.mic_rounded, color: AppColors.primary, size: 36),
        title: const Text('Before Nestiy Record starts'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Nestiy Record records the voices in this room to write the minutes. Please confirm:', style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 8),
            CheckboxListTile(
              key: const ValueKey('record-allowed-room'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: allowed,
              onChanged: (v) => setLocal(() => allowed = v ?? false),
              title: const Text('Recording is allowed in this room'),
            ),
            CheckboxListTile(
              key: const ValueKey('record-allowed-people'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: told,
              onChanged: (v) => setLocal(() => told = v ?? false),
              title: const Text('Everyone here knows and agrees to be recorded'),
            ),
          ],
        ),
        actions: [
          TextButton(key: const ValueKey('record-allowed-cancel'), onPressed: () => Get.back(result: false), child: const Text('Cancel')),
          FilledButton(
            key: const ValueKey('record-allowed-start'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: allowed && told ? () => Get.back(result: true) : null,
            child: const Text('Start recording'),
          ),
        ],
      ),
    ),
  );
  return ok == true;
}
