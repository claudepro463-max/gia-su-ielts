// Trạng thái chung của app (Riverpod): cài đặt, trạng thái AI, hội thoại, tab đang mở.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db.dart';
import '../services/api.dart';

const kDefaultBackend = String.fromEnvironment('BACKEND_URL', defaultValue: '');
const kDefaultToken = String.fromEnvironment('APP_TOKEN', defaultValue: '');

class Settings {
  final double band;
  final ThemeMode themeMode;
  final String backendUrl;
  final String appToken;
  const Settings({required this.band, required this.themeMode, required this.backendUrl, required this.appToken});

  Settings copyWith({double? band, ThemeMode? themeMode, String? backendUrl, String? appToken}) => Settings(
        band: band ?? this.band,
        themeMode: themeMode ?? this.themeMode,
        backendUrl: backendUrl ?? this.backendUrl,
        appToken: appToken ?? this.appToken,
      );
}

class SettingsNotifier extends Notifier<Settings> {
  @override
  Settings build() {
    final mode = AppDb.kv('theme') ?? 'system';
    return Settings(
      band: double.tryParse(AppDb.kv('band') ?? '') ?? 4.0,
      themeMode: mode == 'light' ? ThemeMode.light : mode == 'dark' ? ThemeMode.dark : ThemeMode.system,
      backendUrl: AppDb.kv('backend_url') ?? kDefaultBackend,
      appToken: AppDb.kv('app_token') ?? kDefaultToken,
    );
  }

  void setBand(double b) {
    final v = (b.clamp(3.0, 6.0) * 2).round() / 2;
    AppDb.setKv('band', '$v');
    state = state.copyWith(band: v);
  }

  void setTheme(ThemeMode m) {
    AppDb.setKv('theme', m == ThemeMode.light ? 'light' : m == ThemeMode.dark ? 'dark' : 'system');
    state = state.copyWith(themeMode: m);
  }

  void setBackend(String url, String token) {
    AppDb.setKv('backend_url', url.trim());
    AppDb.setKv('app_token', token.trim());
    state = state.copyWith(backendUrl: url.trim(), appToken: token.trim());
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, Settings>(SettingsNotifier.new);

final apiProvider = Provider<AiApi>((ref) {
  final s = ref.watch(settingsProvider);
  return AiApi(baseUrl: s.backendUrl, token: s.appToken, deviceId: AppDb.deviceId());
});

final tabProvider = StateProvider<int>((ref) => AppDb.kv('tab') == null ? 0 : int.tryParse(AppDb.kv('tab')!) ?? 0);

/// Đang làm bài thi thử Speaking (để nút Back hỏi trước khi thoát).
final mockRunning = ValueNotifier<bool>(false);

// ---------------- trạng thái kết nối AI ----------------
enum AiState { checking, ok, notSet, notReady, offline, error }

class AiStatus {
  final AiState state;
  final String message;
  final String provider;
  const AiStatus(this.state, this.message, [this.provider = '']);
  bool get usable => state == AiState.ok;
}

class AiStatusNotifier extends Notifier<AiStatus> {
  Timer? _timer;

  @override
  AiStatus build() {
    final api = ref.watch(apiProvider);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 3), (_) => check());
    ref.onDispose(() => _timer?.cancel());
    if (!api.configured) {
      return const AiStatus(AiState.notSet, 'Chưa cấu hình máy chủ AI. Vào Cài đặt để nhập địa chỉ backend.');
    }
    Future.microtask(check);
    return const AiStatus(AiState.checking, 'Đang kết nối gia sư AI…');
  }

  Future<void> check() async {
    final api = ref.read(apiProvider);
    if (!api.configured) {
      state = const AiStatus(AiState.notSet, 'Chưa cấu hình máy chủ AI. Vào Cài đặt để nhập địa chỉ backend.');
      return;
    }
    try {
      final h = await api.health();
      state = h.ready
          ? AiStatus(AiState.ok, 'Gia sư AI sẵn sàng (${h.provider}).', h.provider)
          : AiStatus(AiState.notReady, 'Máy chủ chạy nhưng chưa có API key cho ${h.provider}.', h.provider);
    } on ApiError catch (e) {
      state = AiStatus(e.code == 'offline' || e.code == 'timeout' ? AiState.offline : AiState.error, e.message);
    }
  }
}

final aiStatusProvider = NotifierProvider<AiStatusNotifier, AiStatus>(AiStatusNotifier.new);

// ---------------- hội thoại với gia sư ----------------
const kGreeting = '''### Chào bạn! Mình là gia sư IELTS 1-1 của bạn
Mình sẽ cùng bạn đi từng bước từ **Band 3.0 lên 6.0** với Speaking, Writing và Vocabulary. Giải thích bằng tiếng Việt, luyện tập bằng tiếng Anh, đề bám sát đề thi thật 2025–2026.

**Bảng lệnh gõ nhanh**
- `/vocab` luyện từ vựng
- `/s1` `/s2` `/s3` Speaking Part 1, 2, 3
- `/w1` `/w2` Writing Task 1, Task 2
- `/goiy` xin dàn ý và từ vựng gợi ý
- `/band 4.5` đổi độ khó
- `/web` thông tin về bản học offline

**Cho mình hỏi 2 câu nhé:**
1. Trình độ hiện tại của bạn khoảng mấy chấm (từ 3.0 đến 6.0)?
2. Hôm nay bạn muốn khởi động với phần nào: `/vocab`, `/s1`, `/s2`, `/s3`, `/w1` hay `/w2`?''';

class ChatMsg {
  final int? id;
  final String role;
  final String content;
  final bool err;
  final bool local;
  const ChatMsg(this.id, this.role, this.content, {this.err = false, this.local = false});
  ChatMsg copyWith({int? id, String? content, bool? err}) => ChatMsg(id ?? this.id, role, content ?? this.content, err: err ?? this.err, local: local);
}

class ChatState {
  final List<ChatMsg> messages;
  final bool busy;
  final bool loaded;
  const ChatState(this.messages, {this.busy = false, this.loaded = false});
}

class ChatNotifier extends Notifier<ChatState> {
  ChatCall? _call;
  Timer? _throttle;

  @override
  ChatState build() {
    Future.microtask(_load);
    return const ChatState([ChatMsg(null, 'assistant', kGreeting)]);
  }

  Future<void> _load() async {
    final rows = (await AppDb.loadChat()).where((r) => r.content.trim().isNotEmpty).toList();
    if (rows.isEmpty) {
      state = const ChatState([ChatMsg(null, 'assistant', kGreeting)], loaded: true);
    } else {
      state = ChatState(rows.map((r) => ChatMsg(r.id, r.role, r.content, err: r.err, local: r.local)).toList(), loaded: true);
    }
  }

  void _set(List<ChatMsg> m, {bool? busy}) => state = ChatState(m, busy: busy ?? state.busy, loaded: true);

  Future<ChatMsg> _add(String role, String content, {bool err = false, bool local = false}) async {
    final id = await AppDb.addChat(role, content, err: err, local: local);
    final m = ChatMsg(id, role, content, err: err, local: local);
    _set([...state.messages, m]);
    return m;
  }

  /// Gửi tin nhắn. Trả về false nếu đang bận.
  Future<bool> send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty) return true;
    if (state.busy) return false;
    if (RegExp(r'^/web\b', caseSensitive: false).hasMatch(text)) {
      await _add('user', text);
      await _add('assistant',
          'Bạn đang dùng **bản Android**: các phần **Speaking, Writing, Bài tập và Từ vựng đã chạy offline sẵn**, bài làm được lưu trong máy. Chỉ phần chat và chấm bài bằng AI mới cần mạng.',
          local: true);
      return true;
    }
    final bm = RegExp(r'^/band\s+([3-6](?:[.,]\d)?)', caseSensitive: false).firstMatch(text);
    if (bm != null) {
      ref.read(settingsProvider.notifier).setBand(double.parse(bm.group(1)!.replaceAll(',', '.')));
    }
    await _add('user', text);
    final api = ref.read(apiProvider);
    if (!api.configured) {
      await _add('assistant', 'Gia sư AI chưa được cấu hình. Vào **Cài đặt** (biểu tượng bánh răng) để nhập địa chỉ backend. Trong lúc đó bạn vẫn luyện được ở các tab khác; bài làm đã được lưu.', err: true, local: true);
      return true;
    }
    final history = state.messages
        .where((m) => !m.err && !m.local && m.content.trim().isNotEmpty)
        .toList()
        .reversed
        .take(20)
        .toList()
        .reversed
        .map((m) => {'role': m.role, 'content': m.content})
        .toList();
    if (!history.any((m) => m['role'] == 'user')) history.add({'role': 'user', 'content': text});
    final band = ref.read(settingsProvider).band;
    final placeholder = await _add('assistant', '');
    _set(state.messages, busy: true);
    final call = api.chat(history, band);
    _call = call;
    var content = '';
    void push() {
      final list = [...state.messages];
      final i = list.lastIndexWhere((m) => m.id == placeholder.id);
      if (i >= 0) list[i] = list[i].copyWith(content: content);
      _set(list);
    }

    try {
      await for (final chunk in call.stream) {
        content += chunk;
        _throttle ??= Timer(const Duration(milliseconds: 60), () {
          _throttle = null;
          push();
        });
      }
      _throttle?.cancel();
      _throttle = null;
      if (call.cancelled) {
        content = '$content\n\n*(Đã dừng)*';
      }
      if (content.trim().isEmpty) content = '*(Gia sư không trả lời. Thử gửi lại nhé.)*';
      push();
      await AppDb.updateChat(placeholder.id!, content);
      ref.read(aiStatusProvider.notifier).check();
    } on ApiError catch (e) {
      _throttle?.cancel();
      _throttle = null;
      content = (content.isEmpty ? '' : '$content\n\n') + e.message;
      final list = [...state.messages];
      final i = list.lastIndexWhere((m) => m.id == placeholder.id);
      if (i >= 0) list[i] = list[i].copyWith(content: content, err: true);
      _set(list);
      await AppDb.updateChat(placeholder.id!, content, err: true);
      ref.read(aiStatusProvider.notifier).check();
    } finally {
      _call = null;
      _set(state.messages, busy: false);
    }
    return true;
  }

  void stop() {
    final c = _call;
    c?.cancel();
  }

  Future<void> clear() async {
    stop();
    await AppDb.clearChat();
    state = const ChatState([ChatMsg(null, 'assistant', kGreeting)], loaded: true);
  }
}

final chatProvider = NotifierProvider<ChatNotifier, ChatState>(ChatNotifier.new);
