// Nhận diện giọng nói (Speech-to-Text) và đọc tiếng Anh (Text-to-Speech).
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

enum MicResult { ok, denied, permanentlyDenied, unavailable }

class Speech {
  static final SpeechToText _stt = SpeechToText();
  static bool _inited = false;
  static bool _available = false;
  static void Function(String)? _onFinal;

  /// Id của nút micro đang nghe (null nếu không nghe).
  static final ValueNotifier<String?> activeId = ValueNotifier(null);
  static final ValueNotifier<String> partial = ValueNotifier('');
  static final ValueNotifier<String?> lastError = ValueNotifier(null);

  static Future<MicResult> start(String id, void Function(String finalText) onFinal) async {
    // Xin quyền micro đúng lúc người dùng bấm nút.
    var st = await Permission.microphone.status;
    if (!st.isGranted) st = await Permission.microphone.request();
    if (st.isPermanentlyDenied) return MicResult.permanentlyDenied;
    if (!st.isGranted) return MicResult.denied;
    if (!_inited) {
      try {
        _available = await _stt.initialize(onStatus: _onStatus, onError: _onError);
      } catch (_) {
        _available = false;
      }
      _inited = true;
    }
    if (!_available) return MicResult.unavailable;
    if (_stt.isListening) await _stt.stop();
    _onFinal = onFinal;
    partial.value = '';
    lastError.value = null;
    activeId.value = id;
    try {
      await _stt.listen(
        onResult: (r) {
          if (r.finalResult) {
            partial.value = '';
            final t = r.recognizedWords.trim();
            if (t.isNotEmpty) _onFinal?.call(t);
          } else {
            partial.value = r.recognizedWords;
          }
        },
        localeId: 'en_US',
        listenFor: const Duration(minutes: 2),
        pauseFor: const Duration(seconds: 6),
        listenOptions: SpeechListenOptions(partialResults: true, listenMode: ListenMode.dictation, cancelOnError: true),
      );
    } catch (_) {
      activeId.value = null;
      return MicResult.unavailable;
    }
    return MicResult.ok;
  }

  static Future<void> stop() async {
    try {
      await _stt.stop();
    } catch (_) {}
    activeId.value = null;
    partial.value = '';
  }

  static void _onStatus(String s) {
    if (s == 'done' || s == 'notListening') {
      activeId.value = null;
      partial.value = '';
    }
  }

  static void _onError(SpeechRecognitionError e) {
    activeId.value = null;
    partial.value = '';
    if (e.errorMsg != 'error_no_match' && e.errorMsg != 'error_speech_timeout') {
      lastError.value = 'Lỗi nhận diện giọng nói (${e.errorMsg}).';
    } else {
      lastError.value = 'Chưa nghe rõ, bạn nói lại nhé.';
    }
  }
}

class Tts {
  static final FlutterTts _t = FlutterTts();
  static bool _ready = false;
  static VoidCallback? _onDone;

  static Future<void> _init() async {
    if (_ready) return;
    try {
      final gb = await _t.isLanguageAvailable('en-GB');
      await _t.setLanguage(gb == true ? 'en-GB' : 'en-US');
      await _t.setSpeechRate(0.45);
      await _t.awaitSpeakCompletion(false);
      _t.setCompletionHandler(() {
        final cb = _onDone;
        _onDone = null;
        cb?.call();
      });
    } catch (_) {}
    _ready = true;
  }

  /// Đọc to tiếng Anh. [onDone] chạy khi đọc xong.
  static Future<void> speak(String text, {VoidCallback? onDone}) async {
    await _init();
    try {
      await _t.stop();
      _onDone = onDone;
      await _t.speak(text);
    } catch (_) {
      _onDone = null;
    }
  }

  static Future<void> stop() async {
    _onDone = null;
    try {
      await _t.stop();
    } catch (_) {}
  }
}
