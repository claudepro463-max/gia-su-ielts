// Dữ liệu học tập chuyển từ luyen-ielts.html (assets/data/content.json).
import 'dart:convert';

class SpeakItem {
  final int part;
  final String q;
  final String src;
  final String? topic;
  final List<String>? bullets;
  final String? from;
  final int group;
  const SpeakItem({required this.part, required this.q, required this.src, this.topic, this.bullets, this.from, required this.group});

  /// Câu hỏi kèm gạch đầu dòng (để đọc to và gửi cho AI).
  String get fullText => bullets == null ? q : '$q\nYou should say: ${bullets!.join('; ')}';
}

class P1Topic {
  final String topic, src;
  final List<String> questions;
  const P1Topic(this.topic, this.src, this.questions);
}

class CueCard {
  final String src, title;
  final List<String> bullets, part3;
  const CueCard(this.src, this.title, this.bullets, this.part3);
}

class Tip {
  final String b, t;
  const Tip(this.b, this.t);
}

class W1Task {
  final String src, kind, prompt;
  final List<Map<String, dynamic>> charts;
  const W1Task(this.src, this.kind, this.prompt, this.charts);
  String get tipKey => charts.length > 1 ? 'mix' : charts.first['k'] as String;
}

class W2Task {
  final String src, type, prompt;
  const W2Task(this.src, this.type, this.prompt);
}

class Word {
  final String word, ipa, meaning, example, topic;
  final int level;
  const Word(this.word, this.ipa, this.meaning, this.example, this.level, this.topic);
}

class Exercise {
  final int id;
  final String t; // mcq | gap | err | ord | mat | rw
  final String c; // nhóm bài
  final int l; // cấp độ 1..3
  final String q;
  final List<String> o; // lựa chọn (mcq), đáp án đúng là o[0]
  final List<String> answers; // gap, rw
  final int errIndex; // err
  final List<String> segments; // err
  final String fix; // err
  final List<String> words; // ord
  final List<List<String>> pairs; // mat
  final String x; // giải thích
  const Exercise({
    required this.id,
    required this.t,
    required this.c,
    required this.l,
    this.q = '',
    this.o = const [],
    this.answers = const [],
    this.errIndex = 0,
    this.segments = const [],
    this.fix = '',
    this.words = const [],
    this.pairs = const [],
    required this.x,
  });

  factory Exercise.fromJson(Map<String, dynamic> j) {
    final t = j['t'] as String;
    List<String> strs(dynamic v) => v == null ? const [] : (v as List).map((e) => e.toString()).toList();
    return Exercise(
      id: j['id'] as int,
      t: t,
      c: j['c'] as String,
      l: j['l'] as int,
      q: (j['q'] ?? '') as String,
      o: strs(j['o']),
      answers: (t == 'gap' || t == 'rw') ? strs(j['a']) : const [],
      errIndex: t == 'err' ? j['a'] as int : 0,
      segments: strs(j['s']),
      fix: (j['f'] ?? '') as String,
      words: strs(j['w']),
      pairs: j['p'] == null ? const [] : (j['p'] as List).map((e) => strs(e)).toList(),
      x: (j['x'] ?? '') as String,
    );
  }
}

class Content {
  final List<P1Topic> p1Topics;
  final List<CueCard> cards;
  final List<SpeakItem> part1, part2, part3;
  final List<W1Task> task1;
  final List<W2Task> task2;
  final Map<String, String> types;
  final Map<String, List<Tip>> tips1, tips2;
  final List<MapEntry<String, String>> topics;
  final List<Word> words;
  final List<MapEntry<String, String>> categories;
  final List<Exercise> exercises;

  Content._(this.p1Topics, this.cards, this.part1, this.part2, this.part3, this.task1, this.task2, this.types, this.tips1, this.tips2,
      this.topics, this.words, this.categories, this.exercises);

  static late Content I;

  static Content parse(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    final sp = j['speaking'] as Map<String, dynamic>;
    final p1 = (sp['part1'] as List).map((e) {
      final m = e as Map<String, dynamic>;
      return P1Topic(m['topic'] as String, m['src'] as String, (m['questions'] as List).cast<String>());
    }).toList();
    final cards = (sp['part2'] as List).map((e) {
      final m = e as Map<String, dynamic>;
      return CueCard(m['src'] as String, m['title'] as String, (m['bullets'] as List).cast<String>(), (m['part3'] as List).cast<String>());
    }).toList();
    final part1 = <SpeakItem>[];
    for (var i = 0; i < p1.length; i++) {
      for (final q in p1[i].questions) {
        part1.add(SpeakItem(part: 1, q: q, src: p1[i].src, topic: p1[i].topic, group: i));
      }
    }
    final part2 = [for (var i = 0; i < cards.length; i++) SpeakItem(part: 2, q: cards[i].title, src: cards[i].src, bullets: cards[i].bullets, group: i)];
    final part3 = <SpeakItem>[];
    for (var i = 0; i < cards.length; i++) {
      for (final q in cards[i].part3) {
        part3.add(SpeakItem(part: 3, q: q, src: cards[i].src, from: cards[i].title, group: i));
      }
    }
    final wr = j['writing'] as Map<String, dynamic>;
    final t1 = (wr['task1'] as List).map((e) {
      final m = e as Map<String, dynamic>;
      return W1Task(m['src'] as String, m['kind'] as String, m['prompt'] as String, (m['charts'] as List).cast<Map<String, dynamic>>());
    }).toList();
    final t2 = (wr['task2'] as List).map((e) {
      final m = e as Map<String, dynamic>;
      return W2Task(m['src'] as String, m['type'] as String, m['prompt'] as String);
    }).toList();
    Map<String, List<Tip>> tips(dynamic v) => (v as Map<String, dynamic>).map((k, l) => MapEntry(
        k, (l as List).map((t) => Tip((t as Map)['b'] as String, t['t'] as String)).toList()));
    final voc = j['vocabulary'] as Map<String, dynamic>;
    final topics = (voc['topics'] as List).map((e) => MapEntry((e as Map)['id'] as String, e['name'] as String)).toList();
    final words = (voc['words'] as List).map((e) {
      final m = e as Map<String, dynamic>;
      return Word(m['word'] as String, m['ipa'] as String, m['meaning'] as String, m['example'] as String, m['level'] as int, m['topic'] as String);
    }).toList();
    final ex = j['exercises'] as Map<String, dynamic>;
    final cats = (ex['categories'] as List).map((e) => MapEntry((e as Map)['id'] as String, e['name'] as String)).toList();
    final items = (ex['items'] as List).map((e) => Exercise.fromJson(e as Map<String, dynamic>)).toList();
    return Content._(p1, cards, part1, part2, part3, t1, t2, (wr['types'] as Map).cast<String, String>(), tips(wr['tips1']), tips(wr['tips2']),
        topics, words, cats, items);
  }

  String categoryName(String id) => categories.firstWhere((e) => e.key == id, orElse: () => MapEntry(id, id)).value;
  String topicName(String id) => topics.firstWhere((e) => e.key == id, orElse: () => MapEntry(id, id)).value;
}

const levelNames = {1: 'Band 3.0–4.0', 2: 'Band 4.5–5.0', 3: 'Band 5.5–6.0'};
const levelOptions = [(0, 'Theo band của bạn'), (1, 'Band 3.0–4.0'), (2, 'Band 4.5–5.0'), (3, 'Band 5.5–6.0'), (9, 'Tất cả')];
int levelOfBand(double band) => band <= 4 ? 1 : band <= 5 ? 2 : 3;
