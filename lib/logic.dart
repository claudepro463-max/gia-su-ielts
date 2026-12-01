// Các hàm thuần (không phụ thuộc Flutter) chuyển từ JavaScript của bản HTML gốc.
import 'dart:math';

/// Chuẩn hóa câu trả lời trước khi so đáp án (giống hàm norm() trong HTML).
String norm(String s) {
  var t = s.toLowerCase().replaceAll(RegExp(r"[’‘`]"), "'");
  t = t
      .replaceAll(RegExp(r"\bcan't\b"), 'cannot')
      .replaceAll(RegExp(r"\bwon't\b"), 'will not')
      .replaceAll(RegExp(r"n't\b"), ' not')
      .replaceAll(RegExp(r"\bi'm\b"), 'i am')
      .replaceAll(RegExp(r"\bit's\b"), 'it is');
  t = t.replaceAll(RegExp(r'[.,!?;:"()…]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return t;
}

/// Đếm số từ của bài viết (giống hàm words() trong HTML).
int countWords(String t) => RegExp(r"[A-Za-zÀ-ỹ0-9'’-]+").allMatches(t.trim()).length;

/// Giá trị trục tròn đẹp cho biểu đồ.
double niceMax(double m) {
  if (m <= 0) return 1;
  final p = pow(10, (log(m) / ln10).floor()).toDouble();
  final n = m / p;
  final double f = n <= 1
      ? 1.0
      : n <= 2
          ? 2.0
          : n <= 2.5
              ? 2.5
              : n <= 5
                  ? 5.0
                  : 10.0;
  return f * p;
}

String fmtN(num v) {
  final r = (v * 10).round() / 10;
  return r == r.roundToDouble() ? r.toInt().toString() : r.toString();
}

/// Nhãn nguồn đề: đề thi ngày / tháng, đề dự đoán quý, xu hướng.
String srcLabel(String m) {
  if (RegExp(r'^Q\d').hasMatch(m)) return 'Đề dự đoán ${m.replaceFirst('Q', 'quý ')}';
  if (m.startsWith('Quý')) return 'Đề thi thật ${m.toLowerCase()}';
  if (RegExp(r'^\d{4}$').hasMatch(m)) return m == '2026' ? 'Xu hướng đề 2026' : 'Dạng đề phổ biến 2025';
  return m.length > 7 ? 'Đề thi ngày $m' : 'Đề thi tháng $m';
}

List<T> shuffled<T>(Iterable<T> items, [Random? rnd]) {
  final l = items.toList();
  l.shuffle(rnd ?? Random());
  return l;
}

/// Mô tả số liệu Task 1 bằng chữ để gửi kèm cho AI chấm.
String chartDataText(List<Map<String, dynamic>> charts) {
  final parts = <String>[];
  for (final c in charts) {
    final k = c['k'];
    if (k == 'table') {
      final h = (c['h'] as List).join(' | ');
      final rows = (c['r'] as List).map((r) => (r as List).join(' | '));
      parts.add([h, ...rows].join('\n'));
    } else if (k == 'proc') {
      final st = (c['st'] as List).cast<String>();
      parts.add([for (var i = 0; i < st.length; i++) 'Step ${i + 1}: ${st[i]}'].join('\n'));
    } else if (k == 'pie') {
      final cats = (c['cats'] as List).cast<String>();
      final pies = (c['pies'] as List).cast<Map>();
      parts.add([
        c['n'],
        for (final p in pies) '${p['n']}: ${[for (var j = 0; j < cats.length; j++) '${cats[j]} ${(p['v'] as List)[j]}%'].join(', ')}'
      ].join('\n'));
    } else if (k == 'map') {
      final maps = (c['maps'] as List).cast<Map>();
      parts.add(maps.map((m) {
        final it = (m['it'] as List).cast<List>();
        final names = <String>{for (final t in it) if ((t[0] as String).isNotEmpty) t[0] as String};
        final chairs = it.where((t) => t[5] == 'c').length;
        return '${m['n']}: ${names.join(', ')}${chairs > 0 ? ', chairs: $chairs' : ''}';
      }).join('\n'));
    } else {
      final x = (c['x'] as List).cast<String>();
      final u = (c['u'] ?? '') as String;
      final s = (c['s'] as List).cast<Map>();
      parts.add([
        c['n'],
        for (final ser in s) '${ser['n']}: ${[for (var i = 0; i < x.length; i++) '${x[i]}=${(ser['v'] as List)[i]}$u'].join(', ')}'
      ].join('\n'));
    }
  }
  return parts.join('\n\n');
}
