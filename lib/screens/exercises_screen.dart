// Module 4: Bài tập – 11 dạng + trộn ngẫu nhiên, chấm tự động, giải thích, hỏi AI, lưu tiến độ.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/content.dart';
import '../data/db.dart';
import '../logic.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'home.dart';

class _Done {
  final String val;
  bool ok;
  bool self;
  _Done(this.val, this.ok, {this.self = false});
  Map<String, dynamic> toJson() => {'val': val, 'ok': ok, 'self': self};
  factory _Done.fromJson(Map<String, dynamic> j) => _Done('${j['val']}', j['ok'] == true, self: j['self'] == true);
}

class _XState {
  String cat;
  int lv;
  List<int> ids;
  Map<int, List<int>> perm;
  Map<int, _Done> done;
  Map<int, List<int>> ord;
  Map<int, Map<int, int>> mat;
  String note;
  _XState(this.cat, this.lv, this.ids, this.perm, this.done, this.ord, this.mat, this.note);

  Map<String, dynamic> toJson() => {
        'cat': cat,
        'lv': lv,
        'ids': ids,
        'perm': perm.map((k, v) => MapEntry('$k', v)),
        'done': done.map((k, v) => MapEntry('$k', v.toJson())),
        'ord': ord.map((k, v) => MapEntry('$k', v)),
        'mat': mat.map((k, v) => MapEntry('$k', v.map((a, b) => MapEntry('$a', b)))),
        'note': note,
      };

  factory _XState.fromJson(Map<String, dynamic> j) {
    Map<int, List<int>> li(dynamic m) => (m as Map<String, dynamic>).map((k, v) => MapEntry(int.parse(k), (v as List).cast<int>().toList()));
    return _XState(
      j['cat'] as String,
      j['lv'] as int,
      (j['ids'] as List).cast<int>().toList(),
      li(j['perm']),
      (j['done'] as Map<String, dynamic>).map((k, v) => MapEntry(int.parse(k), _Done.fromJson(v as Map<String, dynamic>))),
      li(j['ord']),
      (j['mat'] as Map<String, dynamic>).map((k, v) => MapEntry(int.parse(k), (v as Map<String, dynamic>).map((a, b) => MapEntry(int.parse(a), b as int)))),
      (j['note'] ?? '') as String,
    );
  }

  static _XState build(String cat, int lvSel, int effLv) {
    final all = Content.I.exercises;
    var pool = [for (final e in all) if ((cat == 'mix' || e.c == cat) && (effLv == 9 || e.l == effLv)) e.id];
    var note = '';
    if (pool.isEmpty) {
      pool = [for (final e in all) if (cat == 'mix' || e.c == cat) e.id];
      note = 'Chưa có câu ở cấp độ này, đang hiện mọi cấp độ.';
    }
    pool = shuffled(pool);
    if (cat == 'mix') pool = pool.take(10).toList();
    final perm = <int, List<int>>{};
    final ord = <int, List<int>>{};
    for (final id in pool) {
      final e = all[id];
      if (e.t == 'mcq') perm[id] = shuffled(List.generate(e.o.length, (j) => j));
      if (e.t == 'ord') {
        List<int> p;
        do {
          p = shuffled(List.generate(e.words.length, (j) => j));
        } while (e.words.length > 1 && List.generate(p.length, (j) => p[j] == j).every((b) => b));
        perm[id] = p;
        ord[id] = [];
      }
      if (e.t == 'mat') perm[id] = shuffled(List.generate(e.pairs.length, (j) => j));
    }
    return _XState(cat, lvSel, pool, perm, {}, ord, {}, note);
  }
}

class ExercisesScreen extends ConsumerStatefulWidget {
  const ExercisesScreen({super.key});
  @override
  ConsumerState<ExercisesScreen> createState() => _ExercisesScreenState();
}

class _ExercisesScreenState extends ConsumerState<ExercisesScreen> {
  late _XState _s;
  final Map<int, TextEditingController> _inputs = {};
  (int, int) _stats = (0, 0);

  @override
  void initState() {
    super.initState();
    final saved = AppDb.kvJson('ex_state');
    _XState? restored;
    if (saved != null) {
      try {
        restored = _XState.fromJson(saved);
      } catch (_) {}
    }
    _s = restored ?? _XState.build('mix', 0, levelOfBand(ref.read(settingsProvider).band));
    _loadStats();
  }

  @override
  void dispose() {
    for (final c in _inputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadStats() async {
    final s = await AppDb.exerciseStats();
    if (mounted) setState(() => _stats = s);
  }

  int _eff(int lvSel) => lvSel == 0 ? levelOfBand(ref.read(settingsProvider).band) : lvSel;

  void _rebuild({String? cat, int? lv}) {
    for (final c in _inputs.values) {
      c.dispose();
    }
    _inputs.clear();
    final newCat = cat ?? _s.cat;
    final newLv = lv ?? _s.lv;
    setState(() => _s = _XState.build(newCat, newLv, _eff(newLv)));
    _save();
  }

  void _save() => AppDb.setKvJson('ex_state', _s.toJson());

  void _answer(Exercise e, String val, bool ok) {
    setState(() => _s.done[e.id] = _Done(val, ok));
    _save();
    AppDb.logExercise(e.id, e.c, ok).then((_) => _loadStats());
  }

  TextEditingController _input(int id) => _inputs.putIfAbsent(id, () => TextEditingController());

  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    ref.listen<Settings>(settingsProvider, (prev, next) {
      if (prev?.band != next.band && _s.lv == 0) _rebuild();
    });
    final c = Content.I;
    final n = _s.ids.length;
    final done = _s.done.length;
    final ok = _s.done.values.where((d) => d.ok).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        PickBox<String>(label: 'Dạng bài', value: _s.cat, items: [for (final e in c.categories) (e.key, e.value)], onChanged: (v) => _rebuild(cat: v)),
        const SizedBox(height: 10),
        PickBox<int>(label: 'Cấp độ', value: _s.lv, items: levelOptions, onChanged: (v) => _rebuild(lv: v)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Đúng $ok/$n${done < n ? ' · còn ${n - done} câu' : ' · hoàn thành!'}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              if (_s.note.isNotEmpty) Text(_s.note, style: TextStyle(fontSize: 13, color: nb.muted)),
              Text('Tổng tiến độ: đã làm ${_stats.$1} câu · đúng ${_stats.$1 == 0 ? 0 : (_stats.$2 * 100 / _stats.$1).round()}%',
                  style: TextStyle(fontSize: 13, color: nb.muted)),
            ]),
          ),
          OutlinedButton(onPressed: () => _rebuild(), child: const Text('Bộ câu mới')),
        ]),
        const SizedBox(height: 12),
        for (var k = 0; k < _s.ids.length; k++) Padding(padding: const EdgeInsets.only(bottom: 10), child: _card(k + 1, c.exercises[_s.ids[k]], nb)),
        Text('11 dạng bài, tự chấm ngay, không cần mạng. Dạng Viết lại câu và Dịch có đáp án mẫu; nếu cách viết của bạn khác, bấm "Hỏi gia sư AI" để được chấm kỹ.',
            style: TextStyle(fontSize: 13, color: nb.muted)),
      ],
    );
  }

  Widget _card(int no, Exercise e, Nb nb) {
    final d = _s.done[e.id];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: nb.paper,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: d == null ? nb.line : (d.ok ? nb.ok : nb.red), width: d == null ? 1 : 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$no. ${Content.I.categoryName(e.c)} · ${levelNames[e.l]}', style: TextStyle(fontSize: 12, color: nb.muted)),
        const SizedBox(height: 4),
        switch (e.t) {
          'mcq' => _mcq(e, d, nb),
          'gap' => _gap(e, d, nb),
          'err' => _err(e, d, nb),
          'ord' => _ord(e, d, nb),
          'mat' => _mat(e, d, nb),
          _ => _rw(e, d, nb),
        },
      ]),
    );
  }

  Widget _q(String t) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(t, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5, height: 1.4)));

  Widget _exp(Exercise e, _Done d, Nb nb) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: d.ok ? 'Chính xác! ' : 'Chưa đúng. ', style: TextStyle(fontWeight: FontWeight.w700, color: d.ok ? nb.ok : nb.red)),
          TextSpan(text: e.x),
        ]), style: TextStyle(fontSize: 14, color: nb.muted, height: 1.4)),
      );

  Widget _opt(String text, {required VoidCallback? onTap, bool right = false, bool wrong = false, required Nb nb}) {
    return Material(
      color: right ? nb.okBg : wrong ? nb.redBg : nb.paper,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: right ? nb.ok : wrong ? nb.red : nb.line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Text(text,
              style: TextStyle(
                fontWeight: right ? FontWeight.w600 : FontWeight.w400,
                decoration: wrong ? TextDecoration.lineThrough : null,
                height: 1.35,
              )),
        ),
      ),
    );
  }

  Widget _mcq(Exercise e, _Done? d, Nb nb) {
    final chosen = d == null ? -1 : int.parse(d.val);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _q(e.q),
      for (final j in _s.perm[e.id]!)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: _opt(e.o[j], nb: nb, right: d != null && j == 0, wrong: d != null && j == chosen && j != 0, onTap: d != null ? null : () => _answer(e, '$j', j == 0)),
        ),
      if (d != null) _exp(e, d, nb),
    ]);
  }

  Widget _gap(Exercise e, _Done? d, Nb nb) {
    final ctrl = _input(e.id);
    void check() {
      final v = ctrl.text.trim();
      if (v.isEmpty) {
        snack(context, 'Bạn hãy gõ đáp án trước nhé.');
        return;
      }
      _answer(e, v, e.answers.any((a) => norm(a) == norm(v)));
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _q(e.q),
      if (d == null)
        Row(children: [
          Expanded(
            child: TextField(
              controller: ctrl,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => check(),
              decoration: const InputDecoration(hintText: 'Gõ đáp án'),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(onPressed: check, child: const Text('Kiểm tra')),
        ])
      else ...[
        Text.rich(TextSpan(children: [
          const TextSpan(text: 'Bạn viết: '),
          TextSpan(text: d.val, style: const TextStyle(fontWeight: FontWeight.w700)),
          if (!d.ok) ...[const TextSpan(text: ' → Đáp án: '), TextSpan(text: e.answers.first, style: const TextStyle(fontWeight: FontWeight.w700))],
        ])),
        _exp(e, d, nb),
      ],
    ]);
  }

  Widget _err(Exercise e, _Done? d, Nb nb) {
    final chosen = d == null ? -1 : int.parse(d.val);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _q('Chạm vào phần bị sai trong câu:'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (var j = 0; j < e.segments.length; j++)
          _opt(e.segments[j], nb: nb, right: d != null && j == e.errIndex, wrong: d != null && j == chosen && j != e.errIndex,
              onTap: d != null ? null : () => _answer(e, '$j', j == e.errIndex)),
      ]),
      if (d != null) ...[
        const SizedBox(height: 8),
        Text.rich(TextSpan(children: [
          const TextSpan(text: 'Sửa: '),
          TextSpan(text: e.segments[e.errIndex], style: const TextStyle(fontWeight: FontWeight.w700)),
          const TextSpan(text: ' → '),
          TextSpan(text: e.fix, style: TextStyle(fontWeight: FontWeight.w700, color: nb.ok)),
        ])),
        _exp(e, d, nb),
      ],
    ]);
  }

  Widget _tok(String t, VoidCallback onTap, Nb nb, {bool placed = false}) => Material(
        color: placed ? nb.paper : nb.blueBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: nb.line)),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9), child: Text(t, style: const TextStyle(height: 1.35))),
        ),
      );

  Widget _ord(Exercise e, _Done? d, Nb nb) {
    final placed = _s.ord[e.id] ??= [];
    if (d != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _q('Sắp xếp thành câu / đoạn đúng:'),
        Text('Bạn xếp: ${d.val}'),
        if (!d.ok) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Đáp án: ${e.words.join(' ')}', style: const TextStyle(fontWeight: FontWeight.w700))),
        _exp(e, d, nb),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _q('Sắp xếp thành câu / đoạn đúng:'),
      Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: nb.line, width: 1.5)),
        child: placed.isEmpty
            ? Padding(padding: const EdgeInsets.all(8), child: Text('Chạm vào các mảnh bên dưới theo đúng thứ tự', style: TextStyle(color: nb.muted, fontSize: 13)))
            : Wrap(spacing: 6, runSpacing: 6, children: [
                for (var k = 0; k < placed.length; k++)
                  _tok(e.words[placed[k]], () {
                    setState(() => placed.removeAt(k));
                    _save();
                  }, nb, placed: true),
              ]),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final j in _s.perm[e.id]!)
          if (!placed.contains(j))
            _tok(e.words[j], () {
              setState(() => placed.add(j));
              _save();
            }, nb),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton(
          onPressed: placed.length < e.words.length
              ? null
              : () {
                  final ok = List.generate(placed.length, (k) => placed[k] == k).every((b) => b);
                  _answer(e, placed.map((j) => e.words[j]).join(' '), ok);
                },
          child: const Text('Kiểm tra'),
        ),
        OutlinedButton(
          onPressed: () {
            setState(() => placed.clear());
            _save();
          },
          child: const Text('Làm lại câu này'),
        ),
      ]),
    ]);
  }

  Widget _mat(Exercise e, _Done? d, Nb nb) {
    final ch = _s.mat[e.id] ??= {};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _q('Nối từ bên trái với cụm phù hợp:'),
      for (var i = 0; i < e.pairs.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            SizedBox(width: 92, child: Text(e.pairs[i][0], style: const TextStyle(fontWeight: FontWeight.w600))),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(border: Border.all(color: nb.line), borderRadius: BorderRadius.circular(10), color: nb.paper),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    isExpanded: true,
                    value: ch[i],
                    hint: const Text('Chọn…'),
                    dropdownColor: nb.paper,
                    items: [for (final j in _s.perm[e.id]!) DropdownMenuItem(value: j, child: Text(e.pairs[j][1], overflow: TextOverflow.ellipsis))],
                    onChanged: d != null
                        ? null
                        : (v) {
                            if (v == null) return;
                            setState(() => ch[i] = v);
                            _save();
                          },
                  ),
                ),
              ),
            ),
            if (d != null) ...[
              const SizedBox(width: 6),
              ch[i] == i
                  ? Icon(Icons.check_circle, color: nb.ok, size: 20)
                  : Tooltip(message: e.pairs[i][1], child: Icon(Icons.cancel, color: nb.red, size: 20)),
            ],
          ]),
        ),
      if (d == null)
        FilledButton(
          onPressed: () {
            if (List.generate(e.pairs.length, (i) => ch[i] == null).any((b) => b)) {
              snack(context, 'Bạn hãy nối hết các dòng trước nhé.');
              return;
            }
            _answer(e, '', List.generate(e.pairs.length, (i) => ch[i] == i).every((b) => b));
          },
          child: const Text('Kiểm tra'),
        )
      else ...[
        for (var i = 0; i < e.pairs.length; i++)
          if (ch[i] != i) Text('${e.pairs[i][0]} → ${e.pairs[i][1]}', style: TextStyle(color: nb.red, fontWeight: FontWeight.w600)),
        _exp(e, d, nb),
      ],
    ]);
  }

  Widget _rw(Exercise e, _Done? d, Nb nb) {
    final ctrl = _input(e.id);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _q(e.c == 'tr' ? 'Dịch sang tiếng Anh:\n${e.q}' : e.q),
      if (d == null) ...[
        TextField(controller: ctrl, minLines: 2, maxLines: 4, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'Viết câu tiếng Anh của bạn')),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () {
            final v = ctrl.text.trim();
            if (v.isEmpty) {
              snack(context, 'Bạn hãy viết câu trước nhé.');
              return;
            }
            _answer(e, v, e.answers.any((a) => norm(a) == norm(v)));
          },
          child: const Text('Kiểm tra'),
        ),
      ] else ...[
        Text.rich(TextSpan(children: [const TextSpan(text: 'Bạn viết: '), TextSpan(text: d.val, style: const TextStyle(fontWeight: FontWeight.w700))])),
        if (d.ok && !d.self)
          _exp(e, d, nb)
        else ...[
          const SizedBox(height: 4),
          Text.rich(TextSpan(children: [const TextSpan(text: 'Đáp án mẫu: '), TextSpan(text: e.answers.first, style: const TextStyle(fontWeight: FontWeight.w700))])),
          if (e.answers.length > 1) Text('Cách khác: ${e.answers.skip(1).join(' / ')}', style: TextStyle(color: nb.muted, fontSize: 13)),
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(e.x, style: TextStyle(color: nb.muted, fontSize: 14))),
          if (d.self) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Bạn tự chấm: đúng ý.', style: TextStyle(color: nb.ok, fontWeight: FontWeight.w600))),
          if (!d.self)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton(
                  onPressed: () {
                    setState(() {
                      d.ok = true;
                      d.self = true;
                    });
                    _save();
                  },
                  child: const Text('Mình viết đúng ý'),
                ),
                OutlinedButton(
                  onPressed: () => sendToTutor(context, ref,
                      '[Bài tập ${Content.I.categoryName(e.c)}]\nĐề: ${e.q}\nCâu của tôi: ${d.val}\nĐáp án mẫu: ${e.answers.first}\nCâu của tôi có đúng không? Nếu sai, sửa giúp và giải thích ngắn.'),
                  child: const Text('Hỏi gia sư AI'),
                ),
              ]),
            ),
        ],
      ],
    ]);
  }
}
