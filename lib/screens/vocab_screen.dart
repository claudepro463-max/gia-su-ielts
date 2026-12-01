// Module 5: Từ vựng – Flashcards (chủ đề, cấp độ, phát âm, đã thuộc) và Sổ tay (thêm, tìm, xóa, nghe).
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/content.dart';
import '../data/db.dart';
import '../services/speech.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/common.dart';

class VocabScreen extends ConsumerStatefulWidget {
  const VocabScreen({super.key});
  @override
  ConsumerState<VocabScreen> createState() => _VocabScreenState();
}

class _VocabScreenState extends ConsumerState<VocabScreen> {
  String _mode = 'flash';
  String _topic = 'all';
  int _lv = 0;
  int _i = 0;
  bool _back = false;
  final _w = TextEditingController(), _m = TextEditingController(), _e = TextEditingController(), _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    _mode = AppDb.kv('v_mode') ?? 'flash';
    _topic = AppDb.kv('v_topic') ?? 'all';
    _lv = int.tryParse(AppDb.kv('v_lv') ?? '') ?? 0;
  }

  @override
  void dispose() {
    for (final c in [_w, _m, _e, _q]) {
      c.dispose();
    }
    super.dispose();
  }

  List<Word> _deck(double band) {
    final lv = _lv == 0 ? levelOfBand(band) : _lv;
    return Content.I.words.where((w) => (lv == 9 || w.level == lv) && (_topic == 'all' || w.topic == _topic)).toList();
  }

  void _move(int d, int n) {
    if (n == 0) return;
    setState(() {
      _i = ((_i + d) % n + n) % n;
      _back = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    final band = ref.watch(settingsProvider).band;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'flash', label: Text('Flashcards')), ButtonSegment(value: 'note', label: Text('Sổ tay từ vựng'))],
          selected: {_mode},
          showSelectedIcon: false,
          onSelectionChanged: (s) {
            setState(() => _mode = s.first);
            AppDb.setKv('v_mode', _mode);
          },
        ),
        const SizedBox(height: 12),
        if (_mode == 'flash') ..._flash(nb, band) else ..._notebook(nb),
      ],
    );
  }

  List<Widget> _flash(Nb nb, double band) {
    final deck = _deck(band);
    if (_i >= deck.length) _i = 0;
    final w = deck.isEmpty ? null : deck[_i];
    final known = w != null && AppDb.known.contains(w.word);
    final knownCount = deck.where((x) => AppDb.known.contains(x.word)).length;
    return [
      PickBox<String>(
        label: 'Chủ đề',
        value: _topic,
        items: [for (final t in Content.I.topics) (t.key, t.value)],
        onChanged: (v) {
          setState(() {
            _topic = v;
            _i = 0;
            _back = false;
          });
          AppDb.setKv('v_topic', v);
        },
      ),
      const SizedBox(height: 10),
      PickBox<int>(
        label: 'Cấp độ',
        value: _lv,
        items: levelOptions,
        onChanged: (v) {
          setState(() {
            _lv = v;
            _i = 0;
            _back = false;
          });
          AppDb.setKv('v_lv', '$v');
        },
      ),
      const SizedBox(height: 10),
      if (w != null) Text('Thẻ ${_i + 1}/${deck.length} · đã thuộc $knownCount', style: TextStyle(color: nb.muted)),
      const SizedBox(height: 8),
      GestureDetector(
        onTap: w == null ? null : () => setState(() => _back = !_back),
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v < -200) _move(1, deck.length);
          if (v > 200) _move(-1, deck.length);
        },
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: _back ? pi : 0),
          duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 380),
          builder: (c, a, _) {
            final showBack = a > pi / 2;
            final face = w == null
                ? _face(nb, [Text('Chưa có từ ở cấp độ này cho chủ đề đã chọn.\nChọn cấp độ "Tất cả" nhé.', textAlign: TextAlign.center, style: TextStyle(color: nb.muted))])
                : showBack
                    ? Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.rotationY(pi),
                        child: _face(nb, [
                          Text(w.meaning, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 8),
                          Text(w.example, textAlign: TextAlign.center, style: TextStyle(color: nb.muted, fontStyle: FontStyle.italic)),
                        ], back: true, known: known),
                      )
                    : _face(nb, [
                        Text(w.word, textAlign: TextAlign.center, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700, height: 1.1)),
                        const SizedBox(height: 6),
                        Text(w.ipa, style: TextStyle(color: nb.red, fontSize: 18)),
                        const SizedBox(height: 6),
                        Text('Chạm để xem nghĩa · vuốt để đổi thẻ', style: TextStyle(color: nb.muted, fontSize: 13)),
                      ], known: known, corner: '${Content.I.topicName(w.topic)} · ${levelNames[w.level]}');
            return Transform(alignment: Alignment.center, transform: Matrix4.identity()..setEntry(3, 2, 0.001)..rotateY(a), child: face);
          },
        ),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton(onPressed: w == null ? null : () => _move(-1, deck.length), child: const Text('Trước')),
        OutlinedButton.icon(onPressed: w == null ? null : () => Tts.speak('${w.word}. ${w.example}'), icon: const Icon(Icons.volume_up_outlined), label: const Text('Nghe')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: nb.ink, foregroundColor: nb.paper),
          onPressed: w == null
              ? null
              : () {
                  AppDb.setKnown(w.word, !known);
                  setState(() {});
                },
          child: Text(known ? 'Chưa thuộc' : 'Đã thuộc'),
        ),
        OutlinedButton(onPressed: w == null ? null : () => _move(1, deck.length), child: const Text('Tiếp')),
        OutlinedButton(
          onPressed: w == null
              ? null
              : () async {
                  if (AppDb.notes.any((n) => n.word == w.word)) {
                    snack(context, 'Từ này đã có trong sổ.');
                    return;
                  }
                  await AppDb.addNote(w.word, w.meaning, w.example);
                  if (mounted) snack(context, 'Đã lưu "${w.word}" vào sổ tay.');
                },
          child: const Text('Lưu vào sổ'),
        ),
      ]),
      const SizedBox(height: 8),
      Text('Nút Nghe dùng giọng đọc có sẵn trong máy, không cần mạng.', style: TextStyle(fontSize: 13, color: nb.muted)),
    ];
  }

  Widget _face(Nb nb, List<Widget> children, {bool back = false, bool known = false, String? corner}) {
    return Container(
      width: double.infinity,
      height: 240,
      padding: const EdgeInsets.fromLTRB(18, 30, 18, 18),
      decoration: BoxDecoration(color: back ? nb.blueBg : nb.paper, borderRadius: BorderRadius.circular(16), border: Border.all(color: nb.line)),
      child: Stack(clipBehavior: Clip.none, children: [
        if (corner != null) Positioned(left: 0, top: -18, child: Text(corner, style: TextStyle(fontSize: 12, color: nb.muted))),
        if (known) Positioned(right: 0, top: -18, child: Text('Đã thuộc', style: TextStyle(fontSize: 12, color: nb.ok, fontWeight: FontWeight.w600))),
        Center(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: children))),
      ]),
    );
  }

  List<Widget> _notebook(Nb nb) {
    final q = _q.text.trim().toLowerCase();
    final list = AppDb.notes.reversed.where((n) => q.isEmpty || '${n.word} ${n.meaning} ${n.example}'.toLowerCase().contains(q)).toList();
    return [
      TextField(controller: _w, decoration: const InputDecoration(labelText: 'Từ / cụm từ tiếng Anh'), textInputAction: TextInputAction.next),
      const SizedBox(height: 8),
      TextField(controller: _m, decoration: const InputDecoration(labelText: 'Nghĩa tiếng Việt'), textInputAction: TextInputAction.next),
      const SizedBox(height: 8),
      TextField(controller: _e, decoration: const InputDecoration(labelText: 'Ví dụ (không bắt buộc)'), textInputAction: TextInputAction.done),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: () async {
          final w = _w.text.trim();
          if (w.isEmpty) {
            snack(context, 'Bạn hãy nhập từ tiếng Anh trước nhé.');
            return;
          }
          await AppDb.addNote(w, _m.text.trim(), _e.text.trim());
          _w.clear();
          _m.clear();
          _e.clear();
          _q.clear();
          if (mounted) setState(() {});
        },
        child: const Text('Thêm vào sổ'),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _q,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(hintText: 'Tìm trong sổ…', prefixIcon: Icon(Icons.search)),
      ),
      const SizedBox(height: 10),
      if (list.isEmpty)
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(q.isEmpty ? 'Sổ tay đang trống. Thêm từ mới từ bài sửa của gia sư nhé.' : 'Không tìm thấy từ nào.', style: TextStyle(color: nb.muted)),
        ),
      for (final n in list)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          decoration: BoxDecoration(color: nb.paper, borderRadius: BorderRadius.circular(12), border: Border.all(color: nb.line)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n.word, style: const TextStyle(fontWeight: FontWeight.w700)),
                if (n.meaning.isNotEmpty) Text(n.meaning),
                if (n.example.isNotEmpty) Text(n.example, style: TextStyle(color: nb.muted, fontSize: 13)),
              ]),
            ),
            IconButton(tooltip: 'Nghe', icon: const Icon(Icons.volume_up_outlined), onPressed: () => Tts.speak(n.example.isEmpty ? n.word : '${n.word}. ${n.example}')),
            IconButton(
              tooltip: 'Xóa',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                await AppDb.deleteNote(n.id);
                if (!mounted) return;
                setState(() {});
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(
                    content: Text('Đã xóa "${n.word}"'),
                    action: SnackBarAction(
                      label: 'Hoàn tác',
                      onPressed: () async {
                        await AppDb.addNote(n.word, n.meaning, n.example);
                        if (mounted) setState(() {});
                      },
                    ),
                  ));
              },
            ),
          ]),
        ),
    ];
  }
}
