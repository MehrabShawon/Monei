import 'package:flutter_test/flutter_test.dart';
import 'package:xpense_clone/models.dart';
import 'package:xpense_clone/state.dart';
import 'package:xpense_clone/voice_entry.dart';
import 'package:xpense_clone/voice_parse.dart';

void main() {
  group('voice multi + datetime (v1.0.18)', () {
    test('relative Bangla date/time', () {
      final now = DateTime(2026, 12, 14, 20, 35);
      expect(parseRelativeDateTime('ajke shokale 10 tay biryani khaisi', now: now),
          DateTime(2026, 12, 14, 10));
      expect(parseRelativeDateTime('gotokal rate cha khaisi', now: now),
          DateTime(2026, 12, 13, 21));
      expect(parseRelativeDateTime('biryani 50 taka', now: now), isNull);
    });

    test('mocked API JSON: 4 separate entries', () {
      final s = AppState();
      s.categories = [
        Category()..name = 'Transportation'..type = 'expense',
        Category()..name = 'Food'..type = 'expense',
        Category()..name = 'Others'..type = 'income',
      ];
      s.accounts = [Account()..name = 'Shan'];
      final r = voiceParsesFromJson({
        'transcript': 'rickshaw 50, biryani 30, cha 20, ammu 1000 pathaise',
        'entries': [
          {'description': 'Rickshaw', 'amount': 50, 'type': 'expense',
           'category': 'Transportation', 'account': 'Shan', 'datetime': null},
          {'description': 'Biryani', 'amount': 30, 'type': 'expense',
           'category': 'Food', 'account': null,
           'datetime': '2026-12-14T10:00:00'},
          {'description': 'Tea', 'amount': 20, 'type': 'expense',
           'category': 'Food', 'account': null, 'datetime': null},
          {'description': 'Mother sent', 'amount': 1000, 'type': 'income',
           'category': 'Others', 'account': 'Shan', 'datetime': null},
        ],
      }, s);
      expect(r.length, 4);
      expect(r.map((e) => e.amount), [50, 30, 20, 1000]);
      expect(r[3].type, 'income');
      expect(r[1].dateTime, DateTime(2026, 12, 14, 10));
    });

    test('single entry old shape still works', () {
      final s = AppState();
      final r = voiceParsesFromJson(
          {'transcript': 'lunch 50', 'description': 'Lunch', 'amount': 50,
           'type': 'expense', 'category': null, 'account': null}, s);
      expect(r.length, 1);
      expect(r.first.amount, 50);
    });
  });
}
