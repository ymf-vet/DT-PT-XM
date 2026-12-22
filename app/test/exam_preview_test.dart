// 执业兽医考试预览：真题题库完整性 + 大纲解析 + 小游戏纯逻辑测试。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/game/exam_data.dart';
import 'package:yushi/game/exam_logic.dart';
import 'package:yushi/ui/exam_preview.dart';

ExamData _load() {
  final raw = File('assets/exam/questions.json').readAsStringSync();
  return ExamData.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
}

Syllabus _loadSyllabus() {
  final raw = File('assets/exam/syllabus.json').readAsStringSync();
  return Syllabus.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
}

void main() {
  final data = _load();
  final syllabus = _loadSyllabus();

  group('真题题库', () {
    test('题量与结构合法', () {
      expect(data.questions.length, greaterThan(200));
      expect(data.subjects, containsAll(['基础科目', '预防科目', '临床科目']));
      expect(data.years, containsAll([2021, 2023, 2024]));
      for (final q in data.questions) {
        expect(q.options.length, 5, reason: q.id);
        expect(q.answer >= 0 && q.answer < 5, isTrue, reason: q.id);
        expect(q.stem, isNotEmpty, reason: q.id);
        expect(q.subject, isNotEmpty, reason: q.id);
        expect(q.source, isNotEmpty, reason: q.id);
        expect(q.explain, isNotEmpty, reason: q.id);
      }
    });

    test('各科目都有足够题目', () {
      expect(data.bySubject('基础科目').length, greaterThan(100));
      expect(data.bySubject('预防科目').length, greaterThan(30));
      expect(data.bySubject('临床科目').length, greaterThan(60));
    });

    test('课程统计与真题课程一致', () {
      final counts = data.courseCounts;
      expect(counts.isNotEmpty, isTrue);
      expect(counts.values.reduce((a, b) => a + b), lessThanOrEqualTo(data.questions.length));
    });

    test('分类抽题可复现', () {
      final a = pickQuestions(data.questions, 5, 42);
      final b = pickQuestions(data.questions, 5, 42);
      expect(a.map((q) => q.id).toList(), b.map((q) => q.id).toList());
      expect(data.inCategory(a.first.subject), isNotEmpty);
    });

    test('真题可生成连线对', () {
      final pairs = pairsFromQuestions(data.questions, max: 40);
      expect(pairs.length, 40);
      expect(pairs.first.right, isNotEmpty);
      expect(pickPairs(pairs, 5, 7).length, 5);
    });
  });

  group('考试大纲', () {
    test('四个科目与课程大纲解析完整', () {
      expect(syllabus.courses.length, 24);
      expect(syllabus.inSubject('基础科目').length, 6);
      expect(syllabus.inSubject('预防科目').length, 4);
      expect(syllabus.inSubject('临床科目').length, 5);
      expect(syllabus.inSubject('综合应用科目').length, 9);
      expect(syllabus.pointCount, greaterThan(3000));
      for (final c in syllabus.courses) {
        expect(c.units, isNotEmpty, reason: c.name);
        expect(c.pointCount, greaterThan(0), reason: c.name);
      }
    });

    test('大纲条目没有页眉残留', () {
      for (final c in syllabus.courses) {
        for (final u in c.units) {
          expect(u.name.trim(), isNotEmpty);
          expect(u.name.replaceAll(' ', ''), isNot('单元'));
          for (final it in u.items) {
            expect(it.name.replaceAll(' ', ''), isNot('细目'));
          }
        }
      }
    });
  });

  group('小游戏逻辑', () {
    test('消消乐：相邻交换产生三连，非法交换不消除', () {
      final grid = [
        'A', 'A', 'B', 'A', 'C', 'B',
        'C', 'B', 'C', 'A', 'B', 'A',
        'B', 'C', 'B', 'C', 'A', 'C',
        'A', 'B', 'A', 'B', 'C', 'B',
        'C', 'A', 'C', 'A', 'B', 'A',
        'B', 'C', 'B', 'C', 'A', 'C',
      ];
      final hits = matchAfterSwap(grid, 6, 2, 3);
      expect(hits, [0, 1, 2]);
      expect(matchAfterSwap(grid, 6, 0, 3), isEmpty, reason: '不相邻');
    });

    test('消消乐：同列三连也能消', () {
      final grid = [
        'A', 'B', 'C', 'A', 'C', 'B',
        'A', 'C', 'B', 'C', 'B', 'A',
        'B', 'A', 'C', 'B', 'A', 'C',
        'A', 'B', 'A', 'C', 'A', 'B',
        'C', 'A', 'B', 'A', 'C', 'A',
        'B', 'C', 'A', 'B', 'B', 'C',
      ];
      final hits = matchAfterSwap(grid, 6, 12, 18);
      expect(hits, containsAll([0, 6, 12]));
    });

    test('贪吃蛇：穿墙与撞身', () {
      expect(snakeNext([0, 0], [-1, 0], 12, 12), [11, 0]);
      expect(snakeNext([11, 11], [1, 1], 12, 12), [0, 0]);
      expect(snakeHitsBody([3, 3], [
        [3, 3],
        [3, 2]
      ]), isTrue);
      expect(snakeHitsBody([4, 3], [
        [3, 3],
        [3, 2]
      ]), isFalse);
    });

    test('八卦阵方位取实际科目', () {
      expect(baguaCategories(data.questions), containsAll(['基础科目', '预防科目', '临床科目']));
    });
  });

  group('页面', () {
    testWidgets('预览首页加载真题与大纲并显示四种玩法', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: ExamPreviewPage()));
      // 资源为异步读取，需要放进 runAsync 才能完成。
      await tester.runAsync(() async {
        for (var i = 0; i < 40 && find.textContaining('连线配对').evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump();
        }
      });
      await tester.pump();
      expect(find.textContaining('连线配对'), findsOneWidget);
      expect(find.textContaining('消消乐'), findsOneWidget);
      expect(find.text('太极八卦阵'), findsOneWidget);
      expect(find.text('答题贪吃蛇'), findsOneWidget);
      expect(find.textContaining('真题'), findsWidgets);
      // 大纲卡片在列表下方，滚动后可见。
      await tester.drag(find.byType(ListView).last, const Offset(0, -600));
      await tester.pump();
      expect(find.textContaining('考试大纲'), findsOneWidget);
    });
  });
}
