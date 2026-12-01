// Khung chính: header (logo, Band, trạng thái AI, cài đặt) + thanh điều hướng 5 mục.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db.dart';
import '../services/speech.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'chat_screen.dart';
import 'exercises_screen.dart';
import 'settings_screen.dart';
import 'speaking_screen.dart';
import 'vocab_screen.dart';
import 'writing_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with WidgetsBindingObserver {
  final _speakKey = GlobalKey<SpeakingScreenState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Speech.lastError.addListener(_speechError);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Speech.lastError.removeListener(_speechError);
    super.dispose();
  }

  void _speechError() {
    final e = Speech.lastError.value;
    if (e != null && mounted) snack(context, e);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      AppDb.flush(); // lưu ngay bản nháp, câu trả lời khi app xuống nền
      if (state != AppLifecycleState.inactive) Speech.stop();
    } else if (state == AppLifecycleState.resumed) {
      ref.read(aiStatusProvider.notifier).check();
    }
  }

  void _go(int i) {
    Speech.stop();
    ref.read(tabProvider.notifier).state = i;
    AppDb.setKv('tab', '$i');
  }

  Future<void> _onBack() async {
    if (mockRunning.value) {
      final quit = await confirm(context, 'Thoát bài thi thử?', 'Bài thi thử đang làm dở sẽ được giữ lại, bạn có thể tiếp tục sau.', ok: 'Thoát');
      if (quit) _speakKey.currentState?.pauseMock();
      return;
    }
    if (ref.read(tabProvider) != 0) {
      _go(0);
      return;
    }
    await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    final tab = ref.watch(tabProvider);
    final band = ref.watch(settingsProvider).band;
    final ai = ref.watch(aiStatusProvider);
    final dotColor = switch (ai.state) {
      AiState.ok => nb.ok,
      AiState.checking => nb.muted,
      _ => nb.red,
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 16,
          title: Text.rich(TextSpan(children: [
            const TextSpan(text: 'Gia sư '),
            TextSpan(text: 'IELTS', style: TextStyle(color: nb.red)),
          ]), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 21)),
          actions: [
            IconButton(
              tooltip: ai.message,
              onPressed: () => _showStatus(context),
              icon: Icon(Icons.circle, size: 12, color: dotColor),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(border: Border.all(color: nb.line), borderRadius: BorderRadius.circular(10)),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<double>(
                    value: band,
                    dropdownColor: nb.paper,
                    style: TextStyle(color: nb.ink, fontWeight: FontWeight.w600, fontSize: 14),
                    items: [for (final b in [3.0, 3.5, 4.0, 4.5, 5.0, 5.5, 6.0]) DropdownMenuItem(value: b, child: Text('Band ${b.toStringAsFixed(1)}'))],
                    onChanged: (v) {
                      if (v == null) return;
                      ref.read(settingsProvider.notifier).setBand(v);
                      snack(context, 'Đã đặt trình độ Band ${v.toStringAsFixed(1)}. Gia sư AI và bài tập sẽ điều chỉnh độ khó.');
                    },
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Cài đặt',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
            ),
          ],
          bottom: PreferredSize(preferredSize: const Size.fromHeight(1), child: Container(height: 1, color: nb.line)),
        ),
        body: SafeArea(
          top: false,
          child: IndexedStack(index: tab, children: [
            const ChatScreen(),
            SpeakingScreen(key: _speakKey),
            const WritingScreen(),
            const ExercisesScreen(),
            const VocabScreen(),
          ]),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: _go,
          height: 66,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Gia sư AI'),
            NavigationDestination(icon: Icon(Icons.record_voice_over_outlined), selectedIcon: Icon(Icons.record_voice_over), label: 'Speaking'),
            NavigationDestination(icon: Icon(Icons.edit_note_outlined), selectedIcon: Icon(Icons.edit_note), label: 'Writing'),
            NavigationDestination(icon: Icon(Icons.task_alt_outlined), selectedIcon: Icon(Icons.task_alt), label: 'Bài tập'),
            NavigationDestination(icon: Icon(Icons.style_outlined), selectedIcon: Icon(Icons.style), label: 'Từ vựng'),
          ],
        ),
      ),
    );
  }

  void _showStatus(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => Consumer(builder: (c, ref, _) {
        final ai = ref.watch(aiStatusProvider);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Kết nối gia sư AI', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(ai.message),
            const SizedBox(height: 6),
            Text('Speaking, Writing, Bài tập và Từ vựng luôn dùng được khi không có mạng.', style: TextStyle(color: Nb.of(c).muted, fontSize: 13)),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton(onPressed: () => ref.read(aiStatusProvider.notifier).check(), child: const Text('Kiểm tra lại')),
              OutlinedButton(
                onPressed: () {
                  Navigator.pop(c);
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
                },
                child: const Text('Mở Cài đặt'),
              ),
            ]),
          ]),
        );
      }),
    );
  }
}

/// Gửi một nội dung sang tab Gia sư AI (dùng chung cho Speaking, Writing, Bài tập).
Future<void> sendToTutor(BuildContext context, WidgetRef ref, String text) async {
  ref.read(tabProvider.notifier).state = 0;
  AppDb.setKv('tab', '0');
  final ok = await ref.read(chatProvider.notifier).send(text);
  if (!ok && context.mounted) snack(context, 'Gia sư đang trả lời, chờ một chút rồi gửi lại nhé.');
}
