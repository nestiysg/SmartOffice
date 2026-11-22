import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../app/theme.dart';
import '../widgets/dialogs.dart';
import '../widgets/fairy.dart';

/// One line of the conversation, editable before the minutes are written.
class _Line {
  _Line(this.speaker, String text) : ctrl = TextEditingController(text: text);
  String speaker;
  final TextEditingController ctrl;
}

/// Check and correct the conversation before Nestiy's AI writes the minutes from it: change
/// the words, who said a line, rename a person everywhere, or remove a line.
/// Returns the corrected lines (Back keeps them as they were).
class TranscriptReviewPage extends StatefulWidget {
  const TranscriptReviewPage({super.key, required this.said, this.aiWrites = true});
  final List<({String speaker, String text})> said;

  /// Whether the AI writes the minutes next (otherwise the conversation is saved as it is).
  final bool aiWrites;

  @override
  State<TranscriptReviewPage> createState() => _TranscriptReviewPageState();
}

class _TranscriptReviewPageState extends State<TranscriptReviewPage> {
  late final List<_Line> _lines = [for (final s in widget.said) _Line(s.speaker, s.text)];

  List<String> get _people {
    final out = <String>[];
    for (final l in _lines) {
      if (!out.contains(l.speaker)) out.add(l.speaker);
    }
    return out;
  }

  List<({String speaker, String text})> get _result => [
    for (final l in _lines)
      if (l.ctrl.text.trim().isNotEmpty) (speaker: l.speaker.trim().isEmpty ? 'Person' : l.speaker.trim(), text: l.ctrl.text.trim()),
  ];

  @override
  void dispose() {
    for (final l in _lines) {
      l.ctrl.dispose();
    }
    super.dispose();
  }

  /// Who said this line: one of the people, a new name, or rename this person everywhere.
  Future<void> _speaker(_Line line) async {
    final pick = await optionSheet<String>([
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Text('Who said this?', style: heading(18)),
      ),
      for (final p in _people)
        ListTile(
          leading: Icon(p == line.speaker ? Icons.radio_button_checked : Icons.radio_button_off, color: AppColors.primary),
          title: Text(p),
          onTap: () => Get.back(result: 'set:$p'),
        ),
      ListTile(
        leading: const Icon(Icons.person_add_alt_1_outlined),
        title: const Text('Someone else…'),
        onTap: () => Get.back(result: 'new'),
      ),
      ListTile(
        key: const ValueKey('review-rename'),
        leading: const Icon(Icons.edit_outlined),
        title: Text('Rename “${line.speaker}” everywhere…'),
        onTap: () => Get.back(result: 'rename'),
      ),
    ]);
    if (pick == null) return;
    if (pick.startsWith('set:')) {
      setState(() => line.speaker = pick.substring(4));
    } else if (pick == 'new') {
      final name = await textInputDialog('Who said this?', initial: '', action: 'Save');
      if (name != null && name.trim().isNotEmpty) setState(() => line.speaker = name.trim());
    } else if (pick == 'rename') {
      final old = line.speaker;
      final name = await textInputDialog('Rename $old', initial: old, action: 'Rename');
      if (name == null || name.trim().isEmpty) return;
      setState(() {
        for (final l in _lines.where((l) => l.speaker == old)) {
          l.speaker = name.trim();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Get.back(result: _result);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Check the conversation')),
        body: FairyBackdrop(
          sparkles: false,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
                  child: Text(
                    widget.aiWrites
                        ? 'Correct any words or names, then Nestiy writes the minutes from this.'
                        : 'Correct any words or names before the conversation is saved.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    key: const ValueKey('review-list'),
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: _lines.length,
                    itemBuilder: (_, i) {
                      final l = _lines[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: GlassCard(
                          radius: 18,
                          padding: const EdgeInsets.fromLTRB(12, 6, 4, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  ActionChip(
                                    key: ValueKey('review-speaker-$i'),
                                    visualDensity: VisualDensity.compact,
                                    avatar: Icon(Icons.record_voice_over_outlined, size: 16, color: AppColors.primary),
                                    label: Text(l.speaker),
                                    onPressed: () => _speaker(l),
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    key: ValueKey('review-remove-$i'),
                                    tooltip: 'Remove this line',
                                    icon: Icon(Icons.delete_outline, color: AppColors.muted),
                                    onPressed: () => setState(() => _lines.removeAt(i).ctrl.dispose()),
                                  ),
                                ],
                              ),
                              TextField(
                                key: ValueKey('review-text-$i'),
                                controller: l.ctrl,
                                minLines: 1,
                                maxLines: 8,
                                textCapitalization: TextCapitalization.sentences,
                                decoration: const InputDecoration(isDense: true, border: InputBorder.none, filled: false),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: FilledButton.icon(
                    key: const ValueKey('review-done'),
                    onPressed: () => Get.back(result: _result),
                    icon: Icon(widget.aiWrites ? Icons.auto_awesome : Icons.check_rounded),
                    label: Text(widget.aiWrites ? 'Write the minutes' : 'Save'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
