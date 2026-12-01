// Kiểm thử logic chuyển từ HTML và dữ liệu học tập (chạy bằng: flutter test).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gia_su_ielts/data/content.dart';
import 'package:gia_su_ielts/logic.dart';

void main() {
  test('norm() giống bản HTML', () {
    expect(norm("She didn't go to school because of her illness."), norm('She did not go to school because of her illness'));
    expect(norm("I'm keen on playing badminton."), 'i am keen on playing badminton');
    expect(norm('  Globalisation  '), 'globalisation');
  });

  test('đếm từ', () {
    expect(countWords('Some people think that  young people should work.'), 8);
    expect(countWords(''), 0);
  });

  test('niceMax và nhãn nguồn đề', () {
    expect(niceMax(55), 100);
    expect(niceMax(210), 250);
    expect(srcLabel('21/12/2025'), 'Đề thi ngày 21/12/2025');
    expect(srcLabel('12/2025'), 'Đề thi tháng 12/2025');
    expect(srcLabel('Q3/2025'), 'Đề dự đoán quý 3/2025');
    expect(srcLabel('2026'), 'Xu hướng đề 2026');
  });

  test('dữ liệu học tập đầy đủ như bản HTML', () {
    final c = Content.parse(File('assets/data/content.json').readAsStringSync());
    expect(c.part1.length, 104);
    expect(c.part2.length, 26);
    expect(c.part3.length, 78);
    expect(c.task1.length, 10);
    expect(c.task2.length, 35);
    expect(c.words.length, 71);
    expect(c.exercises.length, 105);
    expect(c.categories.length, 12);
    for (final t in c.task1) {
      expect(c.tips1.containsKey(t.tipKey), isTrue);
      expect(chartDataText(t.charts).isNotEmpty, isTrue);
    }
    for (final t in c.task2) {
      expect(c.tips2.containsKey(t.type), isTrue);
    }
    for (final e in c.exercises) {
      if (e.t == 'gap' || e.t == 'rw') {
        expect(e.answers.any((a) => norm(a) == norm(e.answers.first)), isTrue);
      }
      if (e.t == 'err') expect(e.errIndex < e.segments.length, isTrue);
    }
  });
}
