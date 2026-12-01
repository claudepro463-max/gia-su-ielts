// Lưu trữ offline bằng SQLite (thay cho localStorage của bản HTML).
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class ChatRow {
  final int id;
  final String role;
  final String content;
  final bool err;
  final bool local;
  const ChatRow(this.id, this.role, this.content, this.err, this.local);
}

class NoteRow {
  final int id;
  final String word, meaning, example;
  const NoteRow(this.id, this.word, this.meaning, this.example);
}

class MockRow {
  final int id;
  final int createdAt;
  final Map<String, dynamic> data;
  const MockRow(this.id, this.createdAt, this.data);
}

class AppDb {
  static late Database _db;
  static final Map<String, String> _kv = {};
  static final Map<String, String> answers = {}; // Speaking: "part|câu hỏi" -> câu trả lời
  static final Map<String, String> drafts = {}; // Writing: "task|mode|đề" -> bài viết
  static final Set<String> known = {}; // từ đã thuộc
  static final List<NoteRow> notes = []; // sổ tay
  static final Map<String, void Function()> _pending = {};
  static Timer? _flushTimer;

  static Future<void> open() async {
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, 'gia_su_ielts.db'),
      version: 1,
      onCreate: (db, v) async {
        await db.execute('CREATE TABLE kv (k TEXT PRIMARY KEY, v TEXT NOT NULL)');
        await db.execute('CREATE TABLE chat_messages (id INTEGER PRIMARY KEY AUTOINCREMENT, role TEXT NOT NULL, content TEXT NOT NULL, err INTEGER NOT NULL DEFAULT 0, local INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL)');
        await db.execute('CREATE TABLE speaking_answers (k TEXT PRIMARY KEY, part INTEGER NOT NULL, question TEXT NOT NULL, answer TEXT NOT NULL, updated_at INTEGER NOT NULL)');
        await db.execute('CREATE TABLE writing_drafts (k TEXT PRIMARY KEY, task INTEGER NOT NULL, mode TEXT NOT NULL, prompt TEXT NOT NULL, body TEXT NOT NULL, updated_at INTEGER NOT NULL)');
        await db.execute('CREATE TABLE mock_tests (id INTEGER PRIMARY KEY AUTOINCREMENT, created_at INTEGER NOT NULL, data TEXT NOT NULL)');
        await db.execute('CREATE TABLE exercise_log (id INTEGER PRIMARY KEY AUTOINCREMENT, ex_id INTEGER NOT NULL, category TEXT NOT NULL, correct INTEGER NOT NULL, created_at INTEGER NOT NULL)');
        await db.execute('CREATE TABLE known_words (word TEXT PRIMARY KEY)');
        await db.execute('CREATE TABLE notebook (id INTEGER PRIMARY KEY AUTOINCREMENT, word TEXT NOT NULL, meaning TEXT NOT NULL, example TEXT NOT NULL, created_at INTEGER NOT NULL)');
      },
    );
    for (final r in await _db.query('kv')) {
      _kv[r['k'] as String] = r['v'] as String;
    }
    for (final r in await _db.query('speaking_answers')) {
      answers[r['k'] as String] = r['answer'] as String;
    }
    for (final r in await _db.query('writing_drafts')) {
      drafts[r['k'] as String] = r['body'] as String;
    }
    for (final r in await _db.query('known_words')) {
      known.add(r['word'] as String);
    }
    for (final r in await _db.query('notebook', orderBy: 'id')) {
      notes.add(NoteRow(r['id'] as int, r['word'] as String, r['meaning'] as String, r['example'] as String));
    }
    if (notes.isEmpty && kv('notebook_seeded') == null) {
      await addNote("broaden one's horizons", 'mở rộng tầm nhìn', 'Reading books can broaden your horizons.');
      setKv('notebook_seeded', '1');
    }
  }

  static int _now() => DateTime.now().millisecondsSinceEpoch;

  // ---------- cài đặt & trạng thái nhỏ ----------
  static String? kv(String k) => _kv[k];
  static void setKv(String k, String v) {
    _kv[k] = v;
    _db.insert('kv', {'k': k, 'v': v}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Map<String, dynamic>? kvJson(String k) {
    final s = _kv[k];
    if (s == null) return null;
    try {
      return jsonDecode(s) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  static void setKvJson(String k, Object v) => setKv(k, jsonEncode(v));
  static void removeKv(String k) {
    _kv.remove(k);
    _db.delete('kv', where: 'k = ?', whereArgs: [k]);
  }

  static String deviceId() {
    var id = kv('device_id');
    if (id == null) {
      final r = Random.secure();
      id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      setKv('device_id', id);
    }
    return id;
  }

  // ---------- ghi trễ (tránh ghi đĩa mỗi lần gõ phím) ----------
  static void _later(String key, void Function() write) {
    _pending[key] = write;
    _flushTimer?.cancel();
    _flushTimer = Timer(const Duration(milliseconds: 600), flush);
  }

  /// Ghi ngay mọi thay đổi đang chờ (gọi khi app chuyển xuống nền).
  static void flush() {
    _flushTimer?.cancel();
    final jobs = _pending.values.toList();
    _pending.clear();
    for (final j in jobs) {
      j();
    }
  }

  // ---------- hội thoại ----------
  static Future<List<ChatRow>> loadChat() async {
    final rows = await _db.query('chat_messages', orderBy: 'id');
    return rows
        .map((r) => ChatRow(r['id'] as int, r['role'] as String, r['content'] as String, (r['err'] as int) == 1, (r['local'] as int) == 1))
        .toList();
  }

  static Future<int> addChat(String role, String content, {bool err = false, bool local = false}) =>
      _db.insert('chat_messages', {'role': role, 'content': content, 'err': err ? 1 : 0, 'local': local ? 1 : 0, 'created_at': _now()});

  static Future<void> updateChat(int id, String content, {bool err = false}) =>
      _db.update('chat_messages', {'content': content, 'err': err ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  static Future<void> clearChat() => _db.delete('chat_messages');

  // ---------- Speaking ----------
  static void saveAnswer(int part, String question, String text) {
    final k = '$part|$question';
    answers[k] = text;
    _later('ans:$k', () {
      _db.insert('speaking_answers', {'k': k, 'part': part, 'question': question, 'answer': text, 'updated_at': _now()},
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  static Future<int> saveMock(Map<String, dynamic> data) => _db.insert('mock_tests', {'created_at': _now(), 'data': jsonEncode(data)});

  static Future<List<MockRow>> loadMocks() async {
    final rows = await _db.query('mock_tests', orderBy: 'id DESC', limit: 30);
    return rows.map((r) => MockRow(r['id'] as int, r['created_at'] as int, jsonDecode(r['data'] as String) as Map<String, dynamic>)).toList();
  }

  static Future<void> deleteMock(int id) => _db.delete('mock_tests', where: 'id = ?', whereArgs: [id]);

  // ---------- Writing ----------
  static void saveDraft(int task, String mode, String prompt, String body) {
    final k = '$task|$mode|$prompt';
    drafts[k] = body;
    _later('draft:$k', () {
      _db.insert('writing_drafts', {'k': k, 'task': task, 'mode': mode, 'prompt': prompt, 'body': body, 'updated_at': _now()},
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  // ---------- bài tập ----------
  static Future<void> logExercise(int exId, String category, bool correct) =>
      _db.insert('exercise_log', {'ex_id': exId, 'category': category, 'correct': correct ? 1 : 0, 'created_at': _now()});

  /// (số câu đã làm, số câu đúng)
  static Future<(int, int)> exerciseStats() async {
    final r = await _db.rawQuery('SELECT COUNT(*) AS n, COALESCE(SUM(correct),0) AS ok FROM exercise_log');
    return ((r.first['n'] as int?) ?? 0, (r.first['ok'] as int?) ?? 0);
  }

  // ---------- từ vựng ----------
  static void setKnown(String word, bool value) {
    if (value) {
      known.add(word);
      _db.insert('known_words', {'word': word}, conflictAlgorithm: ConflictAlgorithm.ignore);
    } else {
      known.remove(word);
      _db.delete('known_words', where: 'word = ?', whereArgs: [word]);
    }
  }

  static Future<NoteRow> addNote(String word, String meaning, String example) async {
    final id = await _db.insert('notebook', {'word': word, 'meaning': meaning, 'example': example, 'created_at': _now()});
    final n = NoteRow(id, word, meaning, example);
    notes.add(n);
    return n;
  }

  static Future<void> deleteNote(int id) async {
    notes.removeWhere((n) => n.id == id);
    await _db.delete('notebook', where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> resetVocabProgress() async {
    known.clear();
    await _db.delete('known_words');
  }
}
