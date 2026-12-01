// Module 3: Writing – Task 1 (biểu đồ) và Task 2 (6 dạng đề), 3 chế độ luyện, dàn ý, đếm từ, đồng hồ, bản nháp, gửi AI chấm.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/content.dart';
import '../data/db.dart';
import '../logic.dart';
import '../services/speech.dart';
import '../theme.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import 'home.dart';

const _modes = [('full', 'Cả bài'), ('intro', 'Chỉ mở bài (+ overview)'), ('body', 'Một đoạn thân bài')];
const _modeNames = {'full': 'Cả bài', 'intro': 'Mở bài (+ overview)', 'body': 'Một đoạn thân bài'};

class WritingScreen extends ConsumerStatefulWidget {
  const WritingScreen({super.key});
  @override
  ConsumerState<WritingScreen> createState() => _WritingScreenState();
}

class _WritingScreenState extends ConsumerState<WritingScreen> {
  final _text = TextEditingController();
  final _timer = Countdown();
  int _task = 2;
  String _mode = 'full';
  final Map<int, int> _idx = {1: 0, 2: 0};
  String _key = '';

  int get _n => _task == 1 ? Content.I.task1.length : Content.I.task2.length;
  int get _cur => _idx[_task]! % _n;
  String get _prompt => _task == 1 ? Content.I.task1[_cur].prompt : Content.I.task2[_cur].prompt;

  int get _target => _mode == 'full'
      ? (_task == 1 ? 150 : 250)
      : _mode == 'intro'
          ? (_task == 1 ? 50 : 40)
          : (_task == 1 ? 80 : 100);
  int get _time => _mode == 'full' ? (_task == 1 ? 1200 : 2400) : (_mode == 'intro' ? 480 : 720);

  @override
  void initState() {
    super.initState();
    _task = int.tryParse(AppDb.kv('w_task') ?? '') ?? 2;
    _mode = AppDb.kv('w_mode') ?? 'full';
    _idx[1] = int.tryParse(AppDb.kv('w_idx_1') ?? '') ?? 0;
    _idx[2] = int.tryParse(AppDb.kv('w_idx_2') ?? '') ?? 0;
    _text.addListener(() {
      if (_key.isEmpty) return;
      if ((AppDb.drafts[_key] ?? '') != _text.text) AppDb.saveDraft(_task, _mode, _prompt, _text.text);
    });
    _timer.onEnd = () => Tts.speak('Time is up');
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    _timer.dispose();
    super.dispose();
  }

  void _load() {
    _key = '$_task|$_mode|$_prompt';
    _text.text = AppDb.drafts[_key] ?? '';
    _timer.set(_time);
  }

  void _update(void Function() f) {
    setState(() {
      f();
      AppDb.setKv('w_task', '$_task');
      AppDb.setKv('w_mode', _mode);
      AppDb.setKv('w_idx_$_task', '${_idx[_task]}');
      _load();
    });
  }

  void _go(int i) => _update(() => _idx[_task] = ((i % _n) + _n) % _n);

  String _label(int i) {
    if (_task == 1) {
      final t = Content.I.task1[i];
      return '${t.src} · ${t.kind} · ${t.prompt.replaceFirst('The ', '')}';
    }
    final t = Content.I.task2[i];
    return '${t.src} · ${Content.I.types[t.type]!.split(' –').first.split(' (').first} · ${t.prompt}';
  }

  void _send() {
    final t = _text.text.trim();
    if (t.isEmpty) {
      snack(context, 'Bạn hãy viết bài trước nhé.');
      return;
    }
    _timer.stop();
    final head = _task == 1
        ? '[Writing Task 1 – ${_modeNames[_mode]} – ${srcLabel(Content.I.task1[_cur].src)} – ${Content.I.task1[_cur].kind}]'
        : '[Writing Task 2 – ${_modeNames[_mode]} – ${srcLabel(Content.I.task2[_cur].src)} – dạng ${Content.I.types[Content.I.task2[_cur].type]}]';
    final prompt = _task == 1 ? '$_prompt\nSố liệu:\n${chartDataText(Content.I.task1[_cur].charts)}' : _prompt;
    final extra = _mode == 'full'
        ? ''
        : '\nLưu ý: mình chỉ viết ${_mode == 'intro' ? (_task == 1 ? 'câu paraphrase + overview' : 'mở bài') : 'một đoạn thân bài'}. Hãy chấm phần này theo 4 bước và nhận xét riêng cho đúng vai trò của đoạn.';
    sendToTutor(context, ref, '$head\nĐề bài: $prompt\n\nBài của tôi (${countWords(t)} từ):\n$t$extra');
  }

  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    final tips = _task == 1 ? Content.I.tips1[Content.I.task1[_cur].tipKey]! : Content.I.tips2[Content.I.task2[_cur].type]!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        SegmentedButton<int>(
          segments: const [ButtonSegment(value: 1, label: Text('Task 1')), ButtonSegment(value: 2, label: Text('Task 2'))],
          selected: {_task},
          showSelectedIcon: false,
          onSelectionChanged: (s) => _update(() => _task = s.first),
        ),
        const SizedBox(height: 12),
        PickBox<String>(label: 'Chế độ luyện', value: _mode, items: _modes, onChanged: (v) => _update(() => _mode = v)),
        const SizedBox(height: 10),
        PickBox<int>(label: 'Đề', value: _cur, items: [for (var i = 0; i < _n; i++) (i, _label(i))], onChanged: _go),
        const SizedBox(height: 12),
        Sheet(
          ruled: false,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_task == 1) ...[
              SrcChip(srcLabel(Content.I.task1[_cur].src)),
              TagText('Writing Task 1 · Đề ${_cur + 1}/$_n · ${Content.I.task1[_cur].kind}'),
              const SizedBox(height: 4),
              Text(_prompt, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, height: 1.3)),
              const Hint('Summarise the information by selecting and reporting the main features, and make comparisons where relevant. Write at least 150 words.'),
              Task1Charts(Content.I.task1[_cur].charts),
              const Hint('Dạng đề và chủ đề theo đề thật; số liệu là số liệu minh họa để luyện tập. Bấm biểu tượng phóng to để xem chi tiết.'),
            ] else ...[
              SrcChip(srcLabel(Content.I.task2[_cur].src)),
              TagText('Writing Task 2 · Đề ${_cur + 1}/$_n · ${Content.I.types[Content.I.task2[_cur].type]}'),
              const SizedBox(height: 4),
              Text(_prompt, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, height: 1.35)),
              const Hint('Give reasons for your answer and include any relevant examples from your own knowledge or experience. Write at least 250 words.'),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(color: nb.paper, borderRadius: BorderRadius.circular(12), border: Border.all(color: nb.line)),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: true,
              title: const Text('Dàn bài cho dạng đề này', style: TextStyle(fontWeight: FontWeight.w600)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              children: [
                for (var i = 0; i < tips.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: '${i + 1}. '),
                      TextSpan(text: tips[i].b, style: const TextStyle(fontWeight: FontWeight.w700)),
                      TextSpan(text: ' ${tips[i].t}'),
                    ]), style: const TextStyle(height: 1.4)),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
          TimerText(_timer),
          ValueListenableBuilder<bool>(
            valueListenable: _timer.running,
            builder: (_, running, __) => FilledButton(
              style: FilledButton.styleFrom(backgroundColor: nb.ink, foregroundColor: nb.paper),
              onPressed: () => running ? _timer.stop() : _timer.start(),
              child: Text(running ? 'Dừng' : 'Bắt đầu'),
            ),
          ),
          OutlinedButton(onPressed: () => _timer.set(_time), child: const Text('Đặt lại')),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _text,
            builder: (_, v, __) {
              final words = countWords(v.text);
              return Text('$words / $_target từ', style: TextStyle(fontWeight: FontWeight.w700, color: words >= _target ? nb.ok : nb.muted));
            },
          ),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: _text,
          minLines: 12,
          maxLines: null,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: _mode == 'full'
                ? 'Viết bài của bạn bằng tiếng Anh ở đây…'
                : _mode == 'intro'
                    ? (_task == 1 ? 'Viết câu paraphrase đề + đoạn overview…' : 'Viết mở bài: paraphrase đề + câu luận điểm (thesis)…')
                    : 'Viết một đoạn thân bài theo PEEL…',
          ),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(onPressed: _send, child: const Text('Gửi gia sư AI chấm')),
          OutlinedButton(onPressed: () => _go(_cur - 1), child: const Text('Đề trước')),
          OutlinedButton(onPressed: () => _go(_cur + 1), child: const Text('Đề tiếp')),
          OutlinedButton(
            onPressed: () async {
              if (_text.text.isEmpty) return;
              if (await confirm(context, 'Xóa bài viết?', 'Bản nháp của đề này sẽ bị xóa.', ok: 'Xóa')) _text.clear();
            },
            child: const Text('Xóa bài'),
          ),
        ]),
        const SizedBox(height: 10),
        Text('Đề Task 2 lấy theo đề thi thật năm 2025 và xu hướng 2026. Bài viết tự lưu trong máy, kể cả khi không có mạng.',
            style: TextStyle(fontSize: 13, color: nb.muted)),
      ],
    );
  }
}
