// Module 2: Speaking – Part 1/2/3, chọn chủ đề, cue card, đọc đề, micro, đồng hồ, lưu câu trả lời, thi thử 3 phần.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/content.dart';
import '../data/db.dart';
import '../logic.dart';
import '../services/speech.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'home.dart';

class MockStep {
  final int p;
  final String q, src;
  final String? topic;
  final List<String>? bullets;
  const MockStep(this.p, this.q, this.src, {this.topic, this.bullets});
  Map<String, dynamic> toJson() => {'p': p, 'q': q, 'src': src, 'topic': topic, 'bullets': bullets};
  factory MockStep.fromJson(Map<String, dynamic> j) =>
      MockStep(j['p'] as int, j['q'] as String, j['src'] as String, topic: j['topic'] as String?, bullets: (j['bullets'] as List?)?.cast<String>());
  String get full => bullets == null ? q : '$q (You should say: ${bullets!.join('; ')})';
}

class MockTest {
  final List<MockStep> steps;
  int i;
  final List<String> ans;
  bool done;
  bool saved;
  MockTest(this.steps, {this.i = 0, List<String>? ans, this.done = false, this.saved = false}) : ans = ans ?? List.filled(steps.length, '', growable: false);

  Map<String, dynamic> toJson() => {'steps': steps.map((s) => s.toJson()).toList(), 'i': i, 'ans': ans, 'done': done, 'saved': saved};
  factory MockTest.fromJson(Map<String, dynamic> j) => MockTest(
        (j['steps'] as List).map((e) => MockStep.fromJson(e as Map<String, dynamic>)).toList(),
        i: j['i'] as int,
        ans: (j['ans'] as List).cast<String>().toList(),
        done: j['done'] == true,
        saved: j['saved'] == true,
      );

  static MockTest create() {
    final c = Content.I;
    final r = Random();
    final topics = shuffled(List.generate(c.p1Topics.length, (i) => i), r).take(2).toList();
    final steps = <MockStep>[];
    for (var k = 0; k < topics.length; k++) {
      final t = c.p1Topics[topics[k]];
      for (final q in shuffled(t.questions, r).take(k == 0 ? 3 : 2)) {
        steps.add(MockStep(1, q, t.src, topic: t.topic));
      }
    }
    final card = c.cards[r.nextInt(c.cards.length)];
    steps.add(MockStep(2, card.title, card.src, bullets: card.bullets));
    for (final q in card.part3) {
      steps.add(MockStep(3, q, card.src));
    }
    return MockTest(steps);
  }

  String messageForTutor() {
    final p2 = steps.firstWhere((s) => s.p == 2);
    final body = [for (var i = 0; i < steps.length; i++) 'Part ${steps[i].p} – Q${i + 1}: ${steps[i].full}\nMy answer: ${ans[i].isEmpty ? '(bỏ trống)' : ans[i]}'].join('\n\n');
    return '[THI THỬ SPEAKING ĐẦY ĐỦ – ${steps.length} câu, đề Part 2: ${srcLabel(p2.src)}]\n$body\n\n'
        'Yêu cầu chấm: (1) ước lượng band tổng và từng tiêu chí Fluency & Coherence, Lexical Resource, Grammatical Range & Accuracy; '
        'ghi rõ đây là ĐIỂM ƯỚC LƯỢNG CỦA AI, không phải điểm thi chính thức. Pronunciation: câu trả lời được nhập bằng chữ hoặc nhận diện giọng nói nên không chấm được, chỉ nhắc mẹo luyện phát âm; '
        '(2) 3 điểm mạnh; (3) chọn 3 câu trả lời yếu nhất và sửa ngắn gọn theo 4 bước (đánh giá – sửa lỗi – nâng cấp Band 5.0/6.0 – từ vựng bỏ túi); (4) 1 việc cần luyện nhất tuần này.';
  }
}

class SpeakingScreen extends ConsumerStatefulWidget {
  const SpeakingScreen({super.key});
  @override
  ConsumerState<SpeakingScreen> createState() => SpeakingScreenState();
}

class SpeakingScreenState extends ConsumerState<SpeakingScreen> {
  final _ans = TextEditingController();
  final _mockAns = TextEditingController();
  final _timer = Countdown();
  final _mockTimer = Countdown();
  int _part = 1;
  final Map<int, int> _idx = {1: 0, 2: 0, 3: 0};
  String _key = '';
  MockTest? _mock;
  bool _mockVisible = false;
  String _phase = '';

  List<SpeakItem> get _list => _part == 1 ? Content.I.part1 : _part == 2 ? Content.I.part2 : Content.I.part3;
  int get _cur => _idx[_part]! % _list.length;
  SpeakItem get _item => _list[_cur];

  @override
  void initState() {
    super.initState();
    _part = int.tryParse(AppDb.kv('sp_part') ?? '') ?? 1;
    for (final p in [1, 2, 3]) {
      _idx[p] = int.tryParse(AppDb.kv('sp_idx_$p') ?? '') ?? 0;
    }
    final saved = AppDb.kvJson('mock_current');
    if (saved != null) {
      try {
        _mock = MockTest.fromJson(saved);
      } catch (_) {
        _mock = null;
      }
    }
    _ans.addListener(() {
      if (_key.isEmpty) return;
      if ((AppDb.answers[_key] ?? '') != _ans.text) AppDb.saveAnswer(_item.part, _item.q, _ans.text);
    });
    _mockAns.addListener(() {
      final m = _mock;
      if (m == null || m.done || !_mockVisible) return;
      if (m.ans[m.i] != _mockAns.text) {
        m.ans[m.i] = _mockAns.text;
        AppDb.setKvJson('mock_current', m.toJson());
      }
    });
    _mockTimer.onEnd = _mockTimerEnd;
    _timer.onEnd = () => Tts.speak('Time is up');
    _loadQuestion();
  }

  @override
  void dispose() {
    _ans.dispose();
    _mockAns.dispose();
    _timer.dispose();
    _mockTimer.dispose();
    super.dispose();
  }

  void _loadQuestion() {
    final it = _item;
    _key = '${it.part}|${it.q}';
    _ans.text = AppDb.answers[_key] ?? '';
    _timer.set(_part == 1 ? 30 : 60);
  }

  void _go(int i) {
    Speech.stop();
    final n = _list.length;
    setState(() {
      _idx[_part] = ((i % n) + n) % n;
      AppDb.setKv('sp_idx_$_part', '${_idx[_part]}');
      _loadQuestion();
    });
  }

  void _setPart(int p) {
    Speech.stop();
    setState(() {
      _part = p;
      AppDb.setKv('sp_part', '$p');
      _loadQuestion();
    });
  }

  List<(int, String)> _groups() {
    final c = Content.I;
    if (_part == 1) {
      return [for (var t = 0; t < c.p1Topics.length; t++) (c.part1.indexWhere((e) => e.group == t), '${c.p1Topics[t].topic} · ${c.p1Topics[t].src}')];
    }
    return [
      for (var g = 0; g < c.cards.length; g++)
        (_part == 2 ? g : c.part3.indexWhere((e) => e.group == g), '${c.cards[g].src} · ${c.cards[g].title.replaceFirst('Describe ', '')}')
    ];
  }

  int _groupStart() => _part == 2 ? _cur : _list.indexWhere((e) => e.group == _item.group);

  // ---------------- thi thử ----------------
  void _startMock({bool fresh = true}) {
    Speech.stop();
    if (fresh || _mock == null) {
      _mock = MockTest.create();
      AppDb.setKvJson('mock_current', _mock!.toJson());
    }
    setState(() => _mockVisible = true);
    mockRunning.value = !_mock!.done;
    _timer.stop();
    if (!_mock!.done) _showStep();
  }

  void _showStep() {
    final m = _mock!;
    final st = m.steps[m.i];
    _mockAns.text = m.ans[m.i];
    if (st.p == 2) {
      _phase = 'prep';
      Tts.speak("Now I'm going to give you a topic. You have one minute to prepare. ${st.q}");
      _mockTimer.start(60);
    } else {
      _phase = 'talk';
      Tts.speak(st.q);
      _mockTimer.start(st.p == 1 ? 30 : 60);
    }
    setState(() {});
  }

  void _mockTimerEnd() {
    if (!mounted || _mock == null) return;
    if (_phase == 'prep') {
      setState(() => _phase = 'talk');
      Tts.speak('Now, please start speaking.');
      _mockTimer.start(120);
    } else {
      setState(() => _phase = 'over');
    }
  }

  void _mockNext() {
    final m = _mock!;
    Speech.stop();
    m.ans[m.i] = _mockAns.text.trim();
    if (m.i >= m.steps.length - 1) {
      m.done = true;
      _mockTimer.stop();
      Tts.stop();
      mockRunning.value = false;
      if (!m.saved) {
        m.saved = true;
        AppDb.saveMock(m.toJson());
      }
    } else {
      m.i++;
    }
    AppDb.setKvJson('mock_current', m.toJson());
    if (!m.done) {
      _showStep();
    } else {
      setState(() {});
    }
  }

  /// Gọi khi bấm Back trong lúc thi thử: giữ bài làm dở để tiếp tục sau.
  void pauseMock() {
    Speech.stop();
    Tts.stop();
    _mockTimer.stop();
    final m = _mock;
    if (m != null) {
      m.ans[m.i] = _mockAns.text;
      AppDb.setKvJson('mock_current', m.toJson());
    }
    mockRunning.value = false;
    setState(() => _mockVisible = false);
  }

  void _closeDoneMock() {
    AppDb.removeKv('mock_current');
    setState(() {
      _mock = null;
      _mockVisible = false;
    });
    mockRunning.value = false;
  }

  Future<void> _sendMock() async {
    final text = _mock!.messageForTutor();
    _closeDoneMock();
    await sendToTutor(context, ref, text);
  }

  Future<void> _showSavedMocks() async {
    final rows = await AppDb.loadMocks();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(c).size.height * .7,
          child: rows.isEmpty
              ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Chưa có bài thi thử nào được lưu.')))
              : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
                  const Text('Bài thi thử đã lưu', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  for (final r in rows)
                    Builder(builder: (_) {
                      final m = MockTest.fromJson(r.data);
                      final d = DateTime.fromMillisecondsSinceEpoch(r.createdAt);
                      final p2 = m.steps.firstWhere((s) => s.p == 2);
                      final answered = m.ans.where((a) => a.trim().isNotEmpty).length;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(p2.q, maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text('${d.day}/${d.month}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} · đã trả lời $answered/${m.steps.length} câu'),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                            tooltip: 'Gửi gia sư AI chấm',
                            icon: const Icon(Icons.send_rounded),
                            onPressed: () {
                              Navigator.pop(c);
                              sendToTutor(context, ref, m.messageForTutor());
                            },
                          ),
                          IconButton(
                            tooltip: 'Xóa',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              await AppDb.deleteMock(r.id);
                              if (c.mounted) Navigator.pop(c);
                              if (mounted) snack(context, 'Đã xóa bài thi thử.');
                            },
                          ),
                        ]),
                      );
                    }),
                ]),
        ),
      ),
    );
  }

  // ---------------- giao diện ----------------
  @override
  Widget build(BuildContext context) {
    return _mockVisible && _mock != null ? _mockView(context) : _practiceView(context);
  }

  Widget _questionCard(BuildContext context, {required String src, required String tag, required String q, List<String>? bullets, String? hint}) {
    return Sheet(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SrcChip(srcLabel(src)),
        TagText(tag),
        const SizedBox(height: 4),
        Text(q, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, height: 1.3)),
        if (bullets != null) ...[
          const SizedBox(height: 6),
          const Text('You should say:'),
          for (final b in bullets)
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('•  '), Expanded(child: Text(b))]),
            ),
        ],
        if (hint != null) Hint(hint),
      ]),
    );
  }

  Widget _practiceView(BuildContext context) {
    final it = _item;
    final groups = _groups();
    final timers = _part == 1
        ? const [('Nói 30 giây', 30)]
        : _part == 2
            ? const [('Chuẩn bị 1 phút', 60), ('Nói 2 phút', 120)]
            : const [('Nói 1 phút', 60)];
    final hint = _part == 1
        ? 'Trả lời 2–3 câu: ý chính + lý do hoặc ví dụ.'
        : _part == 2
            ? '1 phút chuẩn bị, sau đó nói 1–2 phút. Chuyển sang Part 3 để luyện các câu hỏi thảo luận của đề này.'
            : 'Câu hỏi Part 3 của đề: ${it.from}\nTrả lời theo A.R.E.A: Answer → Reason → Example → Alternative.';
    final paused = _mock != null && !_mock!.done;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        SegmentedButton<int>(
          segments: const [ButtonSegment(value: 1, label: Text('Part 1')), ButtonSegment(value: 2, label: Text('Part 2')), ButtonSegment(value: 3, label: Text('Part 3'))],
          selected: {_part},
          showSelectedIcon: false,
          onSelectionChanged: (s) => _setPart(s.first),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            onPressed: () => _startMock(fresh: !paused),
            icon: const Icon(Icons.timer_outlined),
            label: Text(paused ? 'Tiếp tục bài thi thử' : 'Thi thử đầy đủ 3 phần'),
          ),
          if (paused) OutlinedButton(onPressed: () => _startMock(fresh: true), child: const Text('Thi đề mới')),
          OutlinedButton.icon(onPressed: _showSavedMocks, icon: const Icon(Icons.history), label: const Text('Bài thi đã lưu')),
        ]),
        const SizedBox(height: 12),
        PickBox<int>(
          label: _part == 1 ? 'Chủ đề' : 'Đề Part 2',
          value: _groupStart(),
          items: groups,
          onChanged: _go,
        ),
        const SizedBox(height: 12),
        _questionCard(context,
            src: it.src,
            tag: 'Speaking Part $_part · Câu ${_cur + 1}/${_list.length}${it.topic != null ? ' · ${it.topic}' : ''}',
            q: it.q,
            bullets: it.bullets,
            hint: hint),
        const SizedBox(height: 10),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
          TimerText(_timer),
          for (final t in timers) OutlinedButton(onPressed: () => _timer.start(t.$2), child: Text(t.$1)),
          OutlinedButton.icon(
            onPressed: () => Tts.speak(it.fullText.replaceFirst('\nYou should say:', '. You should say:')),
            icon: const Icon(Icons.volume_up_outlined),
            label: const Text('Nghe đề'),
          ),
        ]),
        const SizedBox(height: 12),
        AnswerField(micId: 'speak', controller: _ans, hint: 'Nói vào micro hoặc gõ câu trả lời bằng tiếng Anh…', minLines: 6),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(
            onPressed: () {
              final a = _ans.text.trim();
              if (a.isEmpty) {
                snack(context, 'Bạn hãy nói hoặc gõ câu trả lời trước nhé.');
                return;
              }
              _timer.stop();
              Speech.stop();
              sendToTutor(context, ref, '[Speaking Part $_part – ${srcLabel(it.src)}]\nQuestion: ${it.fullText}\nMy answer: $a');
            },
            child: const Text('Gửi gia sư AI chấm'),
          ),
          OutlinedButton(onPressed: () => sendToTutor(context, ref, '/goiy\n[Speaking Part $_part] ${it.fullText}'), child: const Text('Xin gợi ý')),
          OutlinedButton(onPressed: () => _go(_cur - 1), child: const Text('Câu trước')),
          OutlinedButton(onPressed: () => _go(_cur + 1), child: const Text('Câu tiếp')),
        ]),
        const SizedBox(height: 10),
        Text(
          'Đề được tổng hợp từ đề thi thật thí sinh ghi lại tại IDP/BC năm 2025 và bộ đề dự đoán quý 3/2025; câu chữ có thể khác đôi chút so với đề gốc. Câu trả lời được tự lưu trong máy.',
          style: TextStyle(fontSize: 13, color: Nb.of(context).muted),
        ),
      ],
    );
  }

  Widget _mockView(BuildContext context) {
    final nb = Nb.of(context);
    final m = _mock!;
    if (m.done) {
      return ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 32), children: [
        Sheet(
          ruled: false,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Hoàn thành bài thi thử', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
            const Hint('Bài thi đã được lưu trong máy. Xem lại câu trả lời, rồi gửi cả bài để gia sư chấm theo tiêu chí IELTS (điểm ước lượng của AI).'),
            const SizedBox(height: 8),
            for (var i = 0; i < m.steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(TextSpan(children: [
                    TextSpan(text: '${i + 1}. Part ${m.steps[i].p}: ', style: const TextStyle(fontWeight: FontWeight.w700)),
                    TextSpan(text: m.steps[i].q),
                  ])),
                  Text(m.ans[i].isEmpty ? '(bỏ trống)' : m.ans[i], style: TextStyle(color: nb.muted, fontSize: 14)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(onPressed: _sendMock, child: const Text('Gửi gia sư AI chấm cả bài')),
          OutlinedButton(onPressed: () => _startMock(fresh: true), child: const Text('Thi đề khác')),
          OutlinedButton(onPressed: _closeDoneMock, child: const Text('Về phần luyện tập')),
        ]),
      ]);
    }
    final st = m.steps[m.i];
    final phaseText = _phase == 'prep'
        ? 'Thời gian chuẩn bị – ghi ý chính'
        : _phase == 'over'
            ? 'Hết giờ – bấm câu tiếp theo khi xong'
            : st.p == 1
                ? 'Trả lời khoảng 30 giây'
                : st.p == 2
                    ? 'Bắt đầu nói – tối đa 2 phút'
                    : 'Trả lời khoảng 1 phút';
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Row(children: [
          Expanded(child: SrcChip('Thi thử · Câu ${m.i + 1}/${m.steps.length} · Part ${st.p}')),
          TextButton(onPressed: pauseMock, child: const Text('Tạm dừng')),
        ]),
        LinearProgressIndicator(value: (m.i + 1) / m.steps.length, color: nb.red, backgroundColor: nb.line, minHeight: 4),
        const SizedBox(height: 10),
        _questionCard(context, src: st.src, tag: 'Part ${st.p}${st.topic != null ? ' · ${st.topic}' : ''}', q: st.q, bullets: st.bullets),
        const SizedBox(height: 10),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 10, runSpacing: 8, children: [
          TimerText(_mockTimer),
          Text(phaseText, style: TextStyle(color: nb.muted)),
          OutlinedButton.icon(onPressed: () => Tts.speak(st.q), icon: const Icon(Icons.volume_up_outlined), label: const Text('Nghe lại câu hỏi')),
        ]),
        const SizedBox(height: 12),
        AnswerField(micId: 'mock', controller: _mockAns, hint: 'Nói vào micro hoặc gõ câu trả lời…', minLines: 5),
        const SizedBox(height: 12),
        FilledButton(onPressed: _mockNext, child: Text(m.i == m.steps.length - 1 ? 'Nộp bài' : 'Câu tiếp theo')),
        const SizedBox(height: 10),
        Text(
          'Thi thử giống phòng thi: máy đọc câu hỏi, đồng hồ tự chạy. Part 1 khoảng 30 giây mỗi câu, Part 2 có 1 phút chuẩn bị và 2 phút nói, Part 3 khoảng 1 phút mỗi câu. Bấm Back hoặc Tạm dừng để làm tiếp sau.',
          style: TextStyle(fontSize: 13, color: nb.muted),
        ),
      ],
    );
  }
}
