// Module 1: Gia sư AI – chat, lệnh nhanh, micro, dừng phản hồi, lưu lịch sử.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/providers.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'settings_screen.dart';

const _commands = [
  ('/vocab', 'Từ vựng'),
  ('/s1', 'Speaking 1'),
  ('/s2', 'Speaking 2'),
  ('/s3', 'Speaking 3'),
  ('/w1', 'Writing 1'),
  ('/w2', 'Writing 2'),
  ('/goiy', 'Gợi ý'),
  ('/web', 'Bản offline'),
];

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});
  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  int _lastCount = 0;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom({bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final pos = _scroll.position;
      if (force || pos.maxScrollExtent - pos.pixels < 220) {
        _scroll.jumpTo(pos.maxScrollExtent);
      }
    });
  }

  Future<void> _send([String? t]) async {
    final text = (t ?? _input.text).trim();
    if (text.isEmpty) return;
    if (t == null) _input.clear();
    final ok = await ref.read(chatProvider.notifier).send(text);
    if (!ok && mounted) snack(context, 'Gia sư đang trả lời, chờ một chút nhé.');
  }

  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    final chat = ref.watch(chatProvider);
    final ai = ref.watch(aiStatusProvider);
    if (chat.messages.length != _lastCount) {
      _toBottom(force: chat.messages.length > _lastCount);
      _lastCount = chat.messages.length;
    } else if (chat.busy) {
      _toBottom();
    }
    return Column(children: [
      if (!ai.usable)
        Material(
          color: ai.state == AiState.checking ? nb.blueBg : nb.redBg,
          child: InkWell(
            onTap: () => ai.state == AiState.notSet
                ? Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen()))
                : ref.read(aiStatusProvider.notifier).check(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(children: [
                Icon(ai.state == AiState.checking ? Icons.sync : Icons.cloud_off_outlined, size: 18, color: nb.ink),
                const SizedBox(width: 8),
                Expanded(child: Text(ai.message, style: const TextStyle(fontSize: 13))),
                Text(ai.state == AiState.notSet ? 'Cài đặt' : 'Thử lại', style: TextStyle(color: nb.blue, fontWeight: FontWeight.w600, fontSize: 13)),
              ]),
            ),
          ),
        ),
      Expanded(
        child: Container(
          color: nb.paper,
          child: CustomPaint(
            painter: RuledPaperPainter(rule: nb.rule, margin: nb.red, marginX: 30),
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(42, 14, 12, 18),
              itemCount: chat.messages.length,
              itemBuilder: (c, i) => _Bubble(chat.messages[i], typing: chat.busy && i == chat.messages.length - 1),
            ),
          ),
        ),
      ),
      Container(height: 1, color: nb.line),
      SizedBox(
        height: 54,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          itemCount: _commands.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (c, i) => ActionChip(
            label: Text.rich(TextSpan(children: [
              TextSpan(text: _commands[i].$1, style: TextStyle(color: nb.red, fontWeight: FontWeight.w700)),
              TextSpan(text: ' ${_commands[i].$2}'),
            ])),
            backgroundColor: nb.paper,
            side: BorderSide(color: nb.line),
            shape: const StadiumBorder(),
            onPressed: () => _send(_commands[i].$1),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: TextField(
              controller: _input,
              minLines: 1,
              maxLines: 5,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Nhập câu trả lời hoặc lệnh, ví dụ /s1'),
            ),
          ),
          const SizedBox(width: 6),
          MicButton(id: 'chat', controller: _input),
          const SizedBox(width: 6),
          SizedBox(
            height: 48,
            child: chat.busy
                ? FilledButton.icon(onPressed: () => ref.read(chatProvider.notifier).stop(), icon: const Icon(Icons.stop_rounded), label: const Text('Dừng'))
                : FilledButton(onPressed: _send, child: const Text('Gửi')),
          ),
        ]),
      ),
      const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: ListeningBar()),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 12, 4),
        child: Row(children: [
          TextButton(
            onPressed: () async {
              if (await confirm(context, 'Cuộc trò chuyện mới?', 'Toàn bộ lịch sử trò chuyện với gia sư sẽ bị xóa khỏi máy.', ok: 'Xóa')) {
                await ref.read(chatProvider.notifier).clear();
              }
            },
            child: Text('Bắt đầu cuộc trò chuyện mới', style: TextStyle(color: nb.muted, decoration: TextDecoration.underline, fontSize: 13)),
          ),
        ]),
      ),
    ]);
  }
}

class _Bubble extends StatelessWidget {
  final ChatMsg m;
  final bool typing;
  const _Bubble(this.m, {this.typing = false});

  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    final me = m.role == 'user';
    final maxW = MediaQuery.of(context).size.width * (me ? .82 : .95);
    return Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxW),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
        decoration: BoxDecoration(
          color: me ? nb.blueBg : (m.err ? nb.redBg : nb.paper),
          border: me ? null : Border.all(color: m.err ? nb.red : nb.line),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(me ? 14 : 4),
            bottomRight: Radius.circular(me ? 4 : 14),
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(me ? 'Bạn' : 'Gia sư', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: me ? nb.blue : nb.red)),
            if (!me && m.content.isNotEmpty && !typing) ...[
              const SizedBox(width: 8),
              InkWell(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: m.content));
                  snack(context, 'Đã sao chép.');
                },
                child: Icon(Icons.copy_rounded, size: 14, color: nb.muted),
              ),
            ],
          ]),
          const SizedBox(height: 2),
          if (me)
            SelectableText(m.content, style: TextStyle(fontSize: 15.5, height: 1.45, color: nb.ink))
          else if (m.content.isEmpty && typing)
            Text('Đang soạn…', style: TextStyle(color: nb.muted, fontStyle: FontStyle.italic))
          else
            SelectionArea(child: Md(m.content)),
        ]),
      ),
    );
  }
}
