// Biểu đồ Writing Task 1: line, bar, pie, table, maps/plans, process, mixed.
import 'dart:math';

import 'package:flutter/material.dart';

import '../logic.dart';
import '../theme.dart';

class Task1Charts extends StatelessWidget {
  final List<Map<String, dynamic>> charts;
  const Task1Charts(this.charts, {super.key});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final c in charts)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text((c['n'] ?? _kindName(c['k'] as String)) as String, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14))),
              IconButton(
                tooltip: 'Phóng to',
                icon: const Icon(Icons.zoom_out_map_rounded, size: 20),
                onPressed: () => _openZoom(context, c),
              ),
            ]),
            ChartBody(c),
          ]),
        ),
    ]);
  }

  static String _kindName(String k) =>
      {'table': 'Bảng số liệu', 'proc': 'Quy trình', 'map': 'Bản đồ / sơ đồ'}[k] ?? 'Biểu đồ';

  void _openZoom(BuildContext context, Map<String, dynamic> c) {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final w = MediaQuery.of(ctx).size.width;
        return Dialog.fullscreen(
          backgroundColor: Nb.of(ctx).paper,
          child: Scaffold(
            appBar: AppBar(title: const Text('Phóng to biểu đồ'), leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx))),
            body: InteractiveViewer(
              constrained: false,
              minScale: 0.6,
              maxScale: 4,
              boundaryMargin: const EdgeInsets.all(80),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(width: max(w - 32, 640), child: ChartBody(c, big: true)),
              ),
            ),
          ),
        );
      },
    );
  }
}

class ChartBody extends StatelessWidget {
  final Map<String, dynamic> c;
  final bool big;
  const ChartBody(this.c, {super.key, this.big = false});

  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    switch (c['k']) {
      case 'table':
        return _table(nb);
      case 'proc':
        return _process(nb);
      case 'bar':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_bars(nb), _legend(nb, (c['s'] as List).map((s) => (s as Map)['n'] as String).toList())]);
      case 'line':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(height: big ? 380 : 260, width: double.infinity, child: CustomPaint(painter: _LinePainter(c, nb))),
          _legend(nb, (c['s'] as List).map((s) => (s as Map)['n'] as String).toList()),
        ]);
      case 'pie':
        final n = (c['pies'] as List).length;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(height: big ? 320 : (n > 1 ? 210 : 240), width: double.infinity, child: CustomPaint(painter: _PiePainter(c, nb))),
          _legend(nb, (c['cats'] as List).cast<String>()),
        ]);
      case 'map':
        final maps = (c['maps'] as List).cast<Map>();
        final hasChairs = maps.any((m) => (m['it'] as List).any((t) => (t as List)[5] == 'c'));
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          LayoutBuilder(builder: (ctx, cons) {
            final side = cons.maxWidth >= 560;
            final tiles = [
              for (final m in maps)
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(m['n'] as String, style: const TextStyle(fontWeight: FontWeight.w600))),
                  AspectRatio(
                    aspectRatio: 100 / 80,
                    child: Container(
                      decoration: BoxDecoration(border: Border.all(color: nb.line), borderRadius: BorderRadius.circular(8)),
                      child: CustomPaint(painter: _MapPainter(m, nb)),
                    ),
                  ),
                ]),
            ];
            if (!side) {
              return Column(children: [for (final t in tiles) Padding(padding: const EdgeInsets.only(bottom: 12), child: t)]);
            }
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = 0; i < tiles.length; i++) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: tiles[i])]
            ]);
          }),
          Wrap(spacing: 12, runSpacing: 4, children: [
            _key(nb.mapWater, 'Nước'),
            _key(nb.mapForest, 'Rừng / cây'),
            _key(nb.mapLand, 'Đất / bàn'),
            _key(nb.mapBuilding, 'Công trình'),
            _key(nb.mapRoad, 'Đường / cửa'),
            _key(nb.mapService, 'Khu dịch vụ'),
            if (hasChairs) _key(nb.mapChair, 'Ghế'),
          ]),
        ]);
    }
    return const SizedBox.shrink();
  }

  Widget _key(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(t, style: const TextStyle(fontSize: 13)),
      ]);

  Widget _legend(Nb nb, List<String> names) {
    if (names.length < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(spacing: 14, runSpacing: 4, children: [for (var j = 0; j < names.length; j++) _key(nb.series[j % nb.series.length], names[j])]),
    );
  }

  Widget _table(Nb nb) {
    final h = (c['h'] as List).cast<String>();
    final rows = (c['r'] as List).map((r) => (r as List).map((e) => '$e').toList()).toList();
    Widget cell(String t, {bool head = false, bool first = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Text(t, textAlign: first ? TextAlign.left : TextAlign.right, style: TextStyle(fontWeight: head ? FontWeight.w700 : FontWeight.w400, fontSize: 14)),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder.all(color: nb.line),
        children: [
          TableRow(decoration: BoxDecoration(color: nb.blueBg), children: [for (var i = 0; i < h.length; i++) cell(h[i], head: true, first: i == 0)]),
          for (final r in rows) TableRow(children: [for (var i = 0; i < r.length; i++) cell(r[i], first: i == 0)]),
        ],
      ),
    );
  }

  Widget _process(Nb nb) {
    final st = (c['st'] as List).cast<String>();
    return Column(children: [
      for (var i = 0; i < st.length; i++) ...[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: nb.blueBg, borderRadius: BorderRadius.circular(10)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(radius: 12, backgroundColor: nb.blue, child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700))),
            const SizedBox(width: 10),
            Expanded(child: Text(st[i], style: const TextStyle(fontSize: 14, height: 1.4))),
          ]),
        ),
        if (i < st.length - 1) Icon(Icons.arrow_downward_rounded, size: 18, color: nb.muted),
      ]
    ]);
  }

  Widget _bars(Nb nb) {
    final x = (c['x'] as List).cast<String>();
    final s = (c['s'] as List).cast<Map>();
    final u = (c['u'] ?? '') as String;
    final mx = niceMax(s.expand((e) => (e['v'] as List).map((v) => (v as num).toDouble())).reduce(max));
    return Column(children: [
      for (var i = 0; i < x.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            SizedBox(width: big ? 160 : 96, child: Text(x[i], style: const TextStyle(fontSize: 13.5, height: 1.2))),
            const SizedBox(width: 8),
            Expanded(
              child: Column(children: [
                for (var j = 0; j < s.length; j++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 1.5),
                    child: LayoutBuilder(builder: (ctx, cons) {
                      final v = ((s[j]['v'] as List)[i] as num).toDouble();
                      final w = max(2.0, (cons.maxWidth - 56) * v / mx);
                      return Row(children: [
                        Container(width: w, height: 13, decoration: BoxDecoration(color: nb.series[j % nb.series.length], borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 6),
                        Text('${fmtN(v)}$u', style: TextStyle(fontSize: 12.5, color: nb.muted)),
                      ]);
                    }),
                  ),
              ]),
            ),
          ]),
        ),
    ]);
  }
}

TextPainter _tp(String t, TextStyle s) => TextPainter(text: TextSpan(text: t, style: s), textDirection: TextDirection.ltr)..layout();

class _LinePainter extends CustomPainter {
  final Map<String, dynamic> c;
  final Nb nb;
  _LinePainter(this.c, this.nb);

  @override
  void paint(Canvas canvas, Size size) {
    const l = 46.0, r = 14.0, t = 10.0, b = 28.0;
    final x = (c['x'] as List).cast<String>();
    final s = (c['s'] as List).cast<Map>();
    final u = (c['u'] ?? '') as String;
    final mx = niceMax(s.expand((e) => (e['v'] as List).map((v) => (v as num).toDouble())).reduce(max));
    final w = size.width, h = size.height;
    double px(int i) => l + (w - l - r) * (x.length == 1 ? .5 : i / (x.length - 1));
    double py(double v) => t + (h - t - b) * (1 - v / mx);
    final grid = Paint()
      ..color = nb.line
      ..strokeWidth = 1;
    final lab = TextStyle(fontSize: 11.5, color: nb.muted);
    for (var k = 0; k <= 4; k++) {
      final v = mx * k / 4, y = py(v);
      canvas.drawLine(Offset(l, y), Offset(w - r, y), grid);
      final tp = _tp('${fmtN(v)}$u', lab);
      tp.paint(canvas, Offset(l - 6 - tp.width, y - tp.height / 2));
    }
    final step = (w < 360 && x.length > 6) ? 2 : 1;
    for (var i = 0; i < x.length; i += step) {
      final tp = _tp(x[i], lab);
      tp.paint(canvas, Offset(px(i) - tp.width / 2, h - b + 8));
    }
    for (var j = 0; j < s.length; j++) {
      final col = nb.series[j % nb.series.length];
      final v = (s[j]['v'] as List).map((e) => (e as num).toDouble()).toList();
      final path = Path()..moveTo(px(0), py(v[0]));
      for (var i = 1; i < v.length; i++) {
        path.lineTo(px(i), py(v[i]));
      }
      canvas.drawPath(
          path,
          Paint()
            ..color = col
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..strokeJoin = StrokeJoin.round);
      final dot = Paint()..color = col;
      for (var i = 0; i < v.length; i++) {
        canvas.drawCircle(Offset(px(i), py(v[i])), 3.5, dot);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) => old.c != c || old.nb != nb;
}

class _PiePainter extends CustomPainter {
  final Map<String, dynamic> c;
  final Nb nb;
  _PiePainter(this.c, this.nb);

  @override
  void paint(Canvas canvas, Size size) {
    final pies = (c['pies'] as List).cast<Map>();
    final n = pies.length;
    final cw = size.width / n;
    final r = max(40.0, min(cw / 2 - 12, (size.height - 30) / 2));
    for (var k = 0; k < n; k++) {
      final v = (pies[k]['v'] as List).map((e) => (e as num).toDouble()).toList();
      final tot = v.fold<double>(0, (a, b) => a + b);
      final center = Offset(cw * (k + .5), r + 2);
      var a0 = -pi / 2;
      for (var j = 0; j < v.length; j++) {
        if (v[j] <= 0) continue;
        final sweep = v[j] / tot * 2 * pi;
        canvas.drawArc(Rect.fromCircle(center: center, radius: r), a0, sweep, true, Paint()..color = nb.series[j % nb.series.length]);
        canvas.drawArc(
            Rect.fromCircle(center: center, radius: r),
            a0,
            sweep,
            true,
            Paint()
              ..color = nb.paper
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2);
        if (v[j] / tot >= .06) {
          final am = a0 + sweep / 2;
          final tp = _tp('${fmtN(v[j])}%', const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white));
          final pos = center + Offset(cos(am), sin(am)) * (r * .64);
          tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
        }
        a0 += sweep;
      }
      final tp = _tp('${pies[k]['n']}', TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: nb.ink));
      tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy + r + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _PiePainter old) => old.c != c || old.nb != nb;
}

class _MapPainter extends CustomPainter {
  final Map m;
  final Nb nb;
  _MapPainter(this.m, this.nb);

  Color _kind(String k) => switch (k) {
        'w' => nb.mapWater,
        'f' => nb.mapForest,
        'a' => nb.mapLand,
        'b' => nb.mapBuilding,
        'r' => nb.mapRoad,
        'p' => nb.mapService,
        _ => nb.mapChair,
      };

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 100, sy = size.height / 80;
    final fs = size.width < 300 ? 10.5 : 12.0;
    final border = Paint()
      ..color = nb.paper
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final raw in (m['it'] as List)) {
      final it = raw as List;
      final label = it[0] as String;
      final rect = Rect.fromLTWH((it[1] as num).toDouble() * sx, (it[2] as num).toDouble() * sy, (it[3] as num).toDouble() * sx, (it[4] as num).toDouble() * sy);
      final rr = RRect.fromRectAndRadius(rect, Radius.circular(it[5] == 'c' ? 2 : 4));
      canvas.drawRRect(rr, Paint()..color = _kind(it[5] as String));
      canvas.drawRRect(rr, border);
      if (label.isEmpty) continue;
      final tp = TextPainter(
        text: TextSpan(text: label, style: TextStyle(fontSize: fs, fontWeight: FontWeight.w600, color: nb.ink)),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: max(rect.width - 2, fs * 4));
      tp.paint(canvas, Offset(rect.center.dx - tp.width / 2, rect.center.dy - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) => old.m != m || old.nb != nb;
}
