// Các thành phần giao diện dùng chung.
import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/speech.dart';
import '../theme.dart';

/// "Trang vở": nền giấy, viền nhẹ, có thể kẻ dòng.
class Sheet extends StatelessWidget {
  final Widget child;
  final bool ruled;
  final EdgeInsets padding;
  final Color? borderColor;
  const Sheet({super.key, required this.child, this.ruled = true, this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 16), this.borderColor});

  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(color: nb.paper, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderColor ?? nb.line)),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: ruled ? RuledPaperPainter(rule: nb.rule, margin: nb.red) : null,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class SrcChip extends StatelessWidget {
  final String text;
  const SrcChip(this.text, {super.key});
  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: nb.blueBg, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: nb.blue)),
    );
  }
}

class TagText extends StatelessWidget {
  final String text;
  const TagText(this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Nb.of(context).red));
}

class Hint extends StatelessWidget {
  final String text;
  const Hint(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(text, style: TextStyle(fontSize: 14, color: Nb.of(context).muted, height: 1.4)),
      );
}

/// Ô chọn có viền, rộng hết chiều ngang (không tràn màn hình với nhãn dài).
class PickBox<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;
  const PickBox({super.key, required this.label, required this.value, required this.items, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    return InputDecorator(
      decoration: InputDecoration(labelText: label, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          dropdownColor: nb.paper,
          items: [for (final it in items) DropdownMenuItem<T>(value: it.$1, child: Text(it.$2, overflow: TextOverflow.ellipsis, maxLines: 1))],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

void snack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 3)));
}

Future<bool> confirm(BuildContext context, String title, String body, {String ok = 'Đồng ý'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Hủy')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(ok)),
      ],
    ),
  );
  return r == true;
}

// ---------------- đồng hồ đếm ngược ----------------
class Countdown {
  final ValueNotifier<int> left = ValueNotifier(0);
  final ValueNotifier<bool> running = ValueNotifier(false);
  final ValueNotifier<bool> done = ValueNotifier(false);
  Timer? _t;
  DateTime? _end;
  VoidCallback? onEnd;

  void set(int sec) {
    stop();
    left.value = sec;
    done.value = false;
  }

  void start([int? sec]) {
    if (sec != null) set(sec);
    if (_t != null || left.value <= 0) return;
    _end = DateTime.now().add(Duration(seconds: left.value));
    running.value = true;
    _t = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
  }

  void _tick() {
    final l = (_end!.difference(DateTime.now()).inMilliseconds / 1000).ceil();
    left.value = l < 0 ? 0 : l;
    if (left.value <= 0) {
      stop();
      done.value = true;
      onEnd?.call();
    }
  }

  void stop() {
    _t?.cancel();
    _t = null;
    running.value = false;
  }

  void dispose() {
    stop();
    left.dispose();
    running.dispose();
    done.dispose();
  }
}

class TimerText extends StatelessWidget {
  final Countdown c;
  const TimerText(this.c, {super.key});
  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: c.done,
      builder: (_, done, __) => ValueListenableBuilder<int>(
        valueListenable: c.left,
        builder: (_, l, __) => Text(
          done ? 'Hết giờ' : '${(l ~/ 60).toString().padLeft(2, '0')}:${(l % 60).toString().padLeft(2, '0')}',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: done ? nb.red : nb.ink, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ),
    );
  }
}

// ---------------- nút micro ----------------
class MicButton extends StatelessWidget {
  final String id;
  final TextEditingController controller;
  const MicButton({super.key, required this.id, required this.controller});

  Future<void> _tap(BuildContext context) async {
    if (Speech.activeId.value == id) {
      await Speech.stop();
      return;
    }
    final r = await Speech.start(id, (t) {
      final v = controller.text;
      controller.text = v.isEmpty || v.endsWith(' ') || v.endsWith('\n') ? '$v$t' : '$v $t';
      controller.selection = TextSelection.collapsed(offset: controller.text.length);
    });
    if (!context.mounted) return;
    switch (r) {
      case MicResult.ok:
        break;
      case MicResult.denied:
        snack(context, 'Bạn chưa cho phép dùng micro. Bạn vẫn có thể gõ, hoặc bấm lại để cấp quyền.');
      case MicResult.permanentlyDenied:
        final go = await confirm(context, 'Cần quyền micro', 'Quyền micro đang bị tắt. Mở Cài đặt của Android để bật quyền Micro cho Gia sư IELTS?', ok: 'Mở Cài đặt');
        if (go) await openAppSettings();
      case MicResult.unavailable:
        snack(context, 'Máy chưa có dịch vụ nhận diện giọng nói (cần ứng dụng Google). Bạn hãy gõ hoặc dùng micro của bàn phím.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    return ValueListenableBuilder<String?>(
      valueListenable: Speech.activeId,
      builder: (_, active, __) {
        final on = active == id;
        return SizedBox(
          width: 48,
          height: 48,
          child: IconButton.outlined(
            tooltip: on ? 'Dừng nghe' : 'Nói bằng micro',
            style: IconButton.styleFrom(
              backgroundColor: on ? nb.red : nb.paper,
              foregroundColor: on ? Colors.white : nb.ink,
              side: BorderSide(color: on ? nb.red : nb.line),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => _tap(context),
            icon: Icon(on ? Icons.stop_rounded : Icons.mic_none_rounded),
          ),
        );
      },
    );
  }
}

/// Dòng chữ "Đang nghe: …" hiển thị khi micro đang bật.
class ListeningBar extends StatelessWidget {
  const ListeningBar({super.key});
  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    return ValueListenableBuilder<String?>(
      valueListenable: Speech.activeId,
      builder: (_, active, __) => active == null
          ? const SizedBox.shrink()
          : ValueListenableBuilder<String>(
              valueListenable: Speech.partial,
              builder: (_, p, __) => Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: nb.redBg, borderRadius: BorderRadius.circular(10)),
                child: Text(p.isEmpty ? 'Đang nghe… nói tiếng Anh nhé' : 'Đang nghe: $p', style: TextStyle(color: nb.ink, fontSize: 14)),
              ),
            ),
    );
  }
}

/// Ô nhập nhiều dòng kèm nút micro.
class AnswerField extends StatelessWidget {
  final String micId;
  final TextEditingController controller;
  final String hint;
  final int minLines;
  final ValueChanged<String>? onChanged;
  const AnswerField({super.key, required this.micId, required this.controller, required this.hint, this.minLines = 6, this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: TextField(
            controller: controller,
            minLines: minLines,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            onChanged: onChanged,
            decoration: InputDecoration(hintText: hint),
          ),
        ),
        const SizedBox(width: 8),
        MicButton(id: micId, controller: controller),
      ]),
      const ListeningBar(),
    ]);
  }
}

// ---------------- markdown đơn giản cho câu trả lời của AI ----------------
class Md extends StatelessWidget {
  final String text;
  const Md(this.text, {super.key});

  static final _inline = RegExp(r'(\*\*[^*]+\*\*|\*[^*\s][^*]*\*|`[^`]+`)');

  List<InlineSpan> _spans(String s, TextStyle base, Nb nb) {
    final out = <InlineSpan>[];
    var i = 0;
    for (final m in _inline.allMatches(s)) {
      if (m.start > i) out.add(TextSpan(text: s.substring(i, m.start)));
      final t = m.group(0)!;
      if (t.startsWith('**')) {
        out.add(TextSpan(text: t.substring(2, t.length - 2), style: const TextStyle(fontWeight: FontWeight.w700)));
      } else if (t.startsWith('`')) {
        out.add(TextSpan(text: t.substring(1, t.length - 1), style: TextStyle(color: nb.blue, backgroundColor: nb.blueBg, fontWeight: FontWeight.w600)));
      } else {
        out.add(TextSpan(text: t.substring(1, t.length - 1), style: const TextStyle(fontStyle: FontStyle.italic)));
      }
      i = m.end;
    }
    if (i < s.length) out.add(TextSpan(text: s.substring(i)));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    final base = TextStyle(fontSize: 15.5, height: 1.5, color: nb.ink);
    final blocks = <Widget>[];
    for (final raw in text.split('\n')) {
      final l = raw.trim();
      if (l.isEmpty) {
        if (blocks.isNotEmpty) blocks.add(const SizedBox(height: 6));
        continue;
      }
      RegExpMatch? m;
      if ((m = RegExp(r'^#{1,6}\s+(.*)$').firstMatch(l)) != null) {
        blocks.add(Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 2),
          child: Text.rich(TextSpan(children: _spans(m!.group(1)!, base, nb)),
              style: base.copyWith(fontWeight: FontWeight.w700, color: nb.red, fontSize: 16)),
        ));
      } else if ((m = RegExp(r'^[-*•]\s+(.*)$').firstMatch(l)) != null) {
        blocks.add(_item('•', m!.group(1)!, base, nb));
      } else if ((m = RegExp(r'^(\d+)[.)]\s+(.*)$').firstMatch(l)) != null) {
        blocks.add(_item('${m!.group(1)}.', m.group(2)!, base, nb));
      } else {
        blocks.add(Text.rich(TextSpan(children: _spans(l, base, nb)), style: base));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: blocks);
  }

  Widget _item(String mark, String s, TextStyle base, Nb nb) => Padding(
        padding: const EdgeInsets.only(left: 2, top: 1, bottom: 1),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 22, child: Text(mark, style: base.copyWith(color: nb.muted))),
          Expanded(child: Text.rich(TextSpan(children: _spans(s, base, nb)), style: base)),
        ]),
      );
}

/// Liên kết tới Cài đặt quyền micro (dùng khi cần).
Future<void> openMicSettings() => openAppSettings();
