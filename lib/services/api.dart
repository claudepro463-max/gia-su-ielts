// Kết nối tới backend Gia sư IELTS (thay cho window.claude.use("sample") của bản HTML).
// API key của AI KHÔNG nằm trong app: app chỉ gọi backend của bạn.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class ApiError implements Exception {
  final String code;
  final String message;
  const ApiError(this.code, this.message);
  @override
  String toString() => message;
}

class Health {
  final bool ready;
  final String provider, model;
  final bool tokenRequired;
  const Health(this.ready, this.provider, this.model, this.tokenRequired);
}

ApiError mapError(Object e) {
  if (e is ApiError) return e;
  if (e is SocketException || e is http.ClientException) {
    return const ApiError('offline', 'Không kết nối được máy chủ AI. Kiểm tra mạng hoặc địa chỉ backend trong Cài đặt.');
  }
  if (e is TimeoutException) return const ApiError('timeout', 'Máy chủ AI phản hồi quá chậm. Thử lại sau nhé.');
  if (e is HandshakeException) return const ApiError('tls', 'Lỗi bảo mật khi kết nối máy chủ (HTTPS).');
  return ApiError('unknown', 'Lỗi không xác định: $e');
}

ApiError errorFromResponse(int status, String body) {
  try {
    final j = jsonDecode(body) as Map<String, dynamic>;
    final err = j['error'] as Map<String, dynamic>;
    return ApiError(err['code'] as String? ?? 'http_$status', err['message'] as String? ?? 'Lỗi máy chủ ($status).');
  } catch (_) {
    if (status == 404) return const ApiError('not_found', 'Địa chỉ backend không đúng (404). Kiểm tra lại trong Cài đặt.');
    return ApiError('http_$status', 'Máy chủ AI trả lỗi HTTP $status.');
  }
}

class AiApi {
  final String baseUrl;
  final String token;
  final String deviceId;
  const AiApi({required this.baseUrl, required this.token, required this.deviceId});

  bool get configured => baseUrl.trim().isNotEmpty;

  Uri _u(String path) {
    var b = baseUrl.trim();
    while (b.endsWith('/')) {
      b = b.substring(0, b.length - 1);
    }
    return Uri.parse('$b$path');
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json; charset=utf-8',
        'X-Device-Id': deviceId,
        if (token.trim().isNotEmpty) 'X-App-Token': token.trim(),
      };

  Future<Health> health() async {
    if (!configured) throw const ApiError('not_set', 'Chưa nhập địa chỉ backend trong Cài đặt.');
    try {
      final r = await http.get(_u('/health'), headers: _headers).timeout(const Duration(seconds: 35));
      if (r.statusCode != 200) throw errorFromResponse(r.statusCode, r.body);
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      return Health(j['ready'] == true, '${j['provider'] ?? ''}', '${j['model'] ?? ''}', j['token_required'] == true);
    } catch (e) {
      throw mapError(e);
    }
  }

  /// Gửi hội thoại, nhận câu trả lời dạng luồng chữ. Gọi [ChatCall.cancel] để dừng.
  ChatCall chat(List<Map<String, String>> messages, double band) {
    final call = ChatCall._();
    call._start(_u('/v1/chat'), _headers, jsonEncode({'messages': messages, 'band': band}));
    return call;
  }
}

class ChatCall {
  ChatCall._();
  final http.Client _client = http.Client();
  final StreamController<String> _ctrl = StreamController<String>();
  StreamSubscription<String>? _sub;
  bool _cancelled = false;

  Stream<String> get stream => _ctrl.stream;
  bool get cancelled => _cancelled;

  Future<void> _start(Uri url, Map<String, String> headers, String body) async {
    try {
      final req = http.Request('POST', url)
        ..headers.addAll(headers)
        ..body = body;
      final resp = await _client.send(req).timeout(const Duration(seconds: 80));
      if (_cancelled) return;
      if (resp.statusCode != 200) {
        final txt = await resp.stream.bytesToString();
        throw errorFromResponse(resp.statusCode, txt);
      }
      _sub = resp.stream.timeout(const Duration(seconds: 90)).transform(utf8.decoder).listen(
        (s) {
          if (!_ctrl.isClosed) _ctrl.add(s);
        },
        onError: (Object e) {
          if (!_ctrl.isClosed && !_cancelled) _ctrl.addError(mapError(e));
          _finish();
        },
        onDone: _finish,
        cancelOnError: true,
      );
    } catch (e) {
      if (!_ctrl.isClosed && !_cancelled) _ctrl.addError(mapError(e));
      _finish();
    }
  }

  void _finish() {
    if (!_ctrl.isClosed) _ctrl.close();
    _client.close();
  }

  void cancel() {
    _cancelled = true;
    _sub?.cancel();
    _finish();
  }
}
