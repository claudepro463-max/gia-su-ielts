// Cài đặt: máy chủ AI, giao diện sáng/tối, Band, dữ liệu.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db.dart';
import '../services/api.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/common.dart';

const kAppVersion = '1.0.0';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _url;
  late final TextEditingController _token;
  bool _testing = false;
  String? _result;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    final s = ref.read(settingsProvider);
    _url = TextEditingController(text: s.backendUrl);
    _token = TextEditingController(text: s.appToken);
  }

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _saveAndTest() async {
    final url = _url.text.trim();
    if (url.isNotEmpty && !RegExp(r'^https?://').hasMatch(url)) {
      setState(() => _result = 'Địa chỉ phải bắt đầu bằng https:// (hoặc http:// khi thử trong mạng nội bộ).');
      return;
    }
    ref.read(settingsProvider.notifier).setBackend(url, _token.text);
    if (url.isEmpty) {
      setState(() => _result = 'Đã xóa địa chỉ backend. Gia sư AI sẽ tạm tắt.');
      return;
    }
    setState(() {
      _testing = true;
      _result = null;
    });
    final api = AiApi(baseUrl: url, token: _token.text, deviceId: AppDb.deviceId());
    String msg;
    try {
      final h = await api.health();
      msg = h.ready
          ? 'Kết nối thành công. Nhà cung cấp: ${h.provider} · model: ${h.model}${h.tokenRequired ? ' · có yêu cầu App token' : ''}.'
          : 'Máy chủ chạy nhưng chưa có API key cho "${h.provider}". Thêm key trên máy chủ rồi thử lại.';
    } on ApiError catch (e) {
      msg = e.message;
    }
    if (!mounted) return;
    setState(() {
      _testing = false;
      _result = msg;
    });
    ref.read(aiStatusProvider.notifier).check();
  }

  @override
  Widget build(BuildContext context) {
    final nb = Nb.of(context);
    final s = ref.watch(settingsProvider);
    Widget section(String t) => Padding(padding: const EdgeInsets.fromLTRB(0, 18, 0, 8), child: Text(t, style: TextStyle(fontWeight: FontWeight.w700, color: nb.red)));
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            section('Máy chủ gia sư AI'),
            Text('App gọi backend của bạn; API key của AI chỉ nằm trên máy chủ, không nằm trong app. Xem hướng dẫn trong file HUONG_DAN.md.',
                style: TextStyle(color: nb.muted, fontSize: 13)),
            const SizedBox(height: 10),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Địa chỉ backend', hintText: 'https://ten-may-chu.onrender.com'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _token,
              obscureText: _obscure,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'App token (nếu máy chủ yêu cầu)',
                suffixIcon: IconButton(icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined), onPressed: () => setState(() => _obscure = !_obscure)),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton(onPressed: _testing ? null : _saveAndTest, child: Text(_testing ? 'Đang kiểm tra…' : 'Lưu & kiểm tra kết nối')),
            if (_result != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_result!)),
            section('Giao diện'),
            SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('Theo máy')),
                ButtonSegment(value: ThemeMode.light, label: Text('Sáng')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Tối')),
              ],
              selected: {s.themeMode},
              showSelectedIcon: false,
              onSelectionChanged: (v) => ref.read(settingsProvider.notifier).setTheme(v.first),
            ),
            section('Trình độ'),
            PickBox<double>(
              label: 'Band hiện tại',
              value: s.band,
              items: [for (final b in [3.0, 3.5, 4.0, 4.5, 5.0, 5.5, 6.0]) (b, 'Band ${b.toStringAsFixed(1)}')],
              onChanged: (v) => ref.read(settingsProvider.notifier).setBand(v),
            ),
            section('Dữ liệu trong máy'),
            Text('Câu trả lời Speaking, bài viết, tiến độ bài tập, từ đã thuộc và sổ tay được lưu trong máy (SQLite) và vẫn còn sau khi tắt app.',
                style: TextStyle(color: nb.muted, fontSize: 13)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton(
                onPressed: () async {
                  if (await confirm(context, 'Xóa lịch sử trò chuyện?', 'Toàn bộ tin nhắn với gia sư AI sẽ bị xóa.', ok: 'Xóa')) {
                    await ref.read(chatProvider.notifier).clear();
                    if (context.mounted) snack(context, 'Đã xóa lịch sử trò chuyện.');
                  }
                },
                child: const Text('Xóa lịch sử trò chuyện'),
              ),
              OutlinedButton(
                onPressed: () async {
                  if (await confirm(context, 'Đặt lại từ đã thuộc?', 'Mọi thẻ đã đánh dấu "Đã thuộc" sẽ trở về chưa thuộc. Sổ tay không bị xóa.', ok: 'Đặt lại')) {
                    await AppDb.resetVocabProgress();
                    if (context.mounted) snack(context, 'Đã đặt lại tiến độ từ vựng.');
                  }
                },
                child: const Text('Đặt lại từ đã thuộc'),
              ),
            ]),
            section('Thông tin'),
            Text('Gia sư IELTS $kAppVersion · bản Android chuyển đổi từ luyen-ielts.html.\nMọi band điểm do AI đưa ra là điểm ước lượng, không phải điểm thi chính thức.',
                style: TextStyle(color: nb.muted, fontSize: 13, height: 1.5)),
          ],
        ),
      ),
    );
  }
}
