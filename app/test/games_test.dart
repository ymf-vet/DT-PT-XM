// 玩中学：题库纪律 + 四类题型答题流程测试。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/game/game_data.dart';
import 'package:yushi/ui/games.dart';

void main() {
  test('题库：四组游戏、题型齐全、答案索引合法、无剂量数字', () {
    expect(gameSets.length, 4);
    expect(gameSets.map((s) => s.key).toSet().length, 4);
    // 扩量后：四组共 ≥320 题（快问快答 ≥140 / 阈值 ≥70 / 滑块 ≥62 / 排序 ≥42）
    final total = gameSets.fold<int>(0, (a, s) => a + s.questions.length);
    expect(total, greaterThanOrEqualTo(320), reason: '题库总数不足：$total');
    final byKey = {for (final s in gameSets) s.key: s.questions.length};
    expect(byKey['quiz']! >= 140, true, reason: '快问快答不足');
    expect(byKey['judge']! >= 70, true, reason: '阈值判断不足');
    expect(byKey['slider']! >= 62, true, reason: '滑块匹配不足');
    expect(byKey['order']! >= 42, true, reason: '步骤排序不足');
    // 排除饮水需求 ml/kg（合法科普单位）；只拦给药剂量与计数单位。
    final dose = RegExp(r'\d+\s*(mg\b|片|粒|支|滴|毫克|毫升)|\d+\s*ml(?!\s*/\s*kg)', caseSensitive: false);
    final seen = <String>{};
    for (final set in gameSets) {
      expect(set.questions.isNotEmpty, true, reason: set.key);
      for (final q in set.questions) {
        expect(seen.add(q.id), true, reason: '题目 id 重复 ${q.id}');
        expect(q.prompt.length > 6, true, reason: q.id);
        expect(q.explain.length > 10, true, reason: '${q.id} 解析太短');
        expect(q.ref.isNotEmpty, true, reason: q.id);
        final body = q.prompt + q.explain + q.options.join();
        expect(dose.hasMatch(body), false, reason: '${q.id} 出现剂量：$body');
        if (q.type == GameType.quiz || q.type == GameType.judge) {
          expect(q.options.length >= 2, true, reason: q.id);
          expect(q.answer >= 0 && q.answer < q.options.length, true, reason: q.id);
        }
        if (q.type == GameType.slider) {
          expect(q.min! < q.max!, true, reason: q.id);
          expect(q.target! >= q.min! && q.target! <= q.max!, true, reason: q.id);
          expect(q.tol! > 0, true, reason: q.id);
        }
        if (q.type == GameType.order) {
          expect(q.orderAnswer!.length, q.options.length, reason: q.id);
          final sorted = [...q.orderAnswer!]..sort();
          for (var i = 0; i < sorted.length; i++) {
            expect(sorted[i], i, reason: '${q.id} orderAnswer 不是 0..n-1 的排列');
          }
        }
      }
    }
    // 四类题型都出现
    final types = gameSets.expand((s) => s.questions).map((q) => q.type).toSet();
    expect(types.containsAll(GameType.values), true);
  });

  test('关键数值题存在且答案正确：RER 指数 0.75 / 停训 28℃ / 绝对禁忌', () {
    final rer = gameSets.expand((s) => s.questions).firstWhere((q) => q.id == 'q_rer');
    expect(rer.options[rer.answer], '0.75');
    final heat = gameSets.expand((s) => s.questions).firstWhere((q) => q.id == 's_heat');
    expect(heat.target, 28);
    final apap = gameSets.expand((s) => s.questions).firstWhere((q) => q.id == 'q_apap');
    expect(apap.options[apap.answer], '绝对禁忌');
    final ugt = gameSets.expand((s) => s.questions).firstWhere((q) => q.id == 's_ugt');
    expect(ugt.target, 0.28);
  });

  testWidgets('游戏中心：四组入口可点开答题页', (tester) async {
    await tester.pumpWidget(MaterialApp(home: GamesPage()));
    await tester.pumpAndSettle();
    expect(find.text('玩中学'), findsWidgets);
    expect(find.text('快问快答'), findsOneWidget);
    expect(find.text('阈值判断'), findsOneWidget);
    expect(find.text('滑块匹配'), findsOneWidget);
    expect(find.text('步骤排序'), findsOneWidget);

    await tester.tap(find.text('快问快答'));
    await tester.pumpAndSettle();
    expect(find.textContaining('快问快答 · 1/'), findsOneWidget);
    expect(find.textContaining('RER'), findsOneWidget);
  });

  testWidgets('快问快答：答对给分、连击、答错解析、下一题', (tester) async {
    await tester.pumpWidget(MaterialApp(home: GamePlayPage(set: gameSets.first)));
    await tester.pumpAndSettle();

    // 第一题 RER 正确答案是 0.75（选项 B）
    await tester.tap(find.text('B. 0.75'));
    await tester.pumpAndSettle();
    expect(find.textContaining('答对了'), findsOneWidget);
    expect(find.textContaining('得分 10'), findsOneWidget);
    expect(find.textContaining('依据：'), findsOneWidget);

    // 下一题：故意答错（选 A，正确答案是 C=60–80），验证解析与不得分
    await tester.tap(find.text('下一题'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A. 20–40'));
    await tester.pumpAndSettle();
    expect(find.textContaining('差一点'), findsOneWidget);
    expect(find.textContaining('得分 10'), findsOneWidget); // 未增加
  });

  testWidgets('快问快答：全部答对可走到结算页', (tester) async {
    final set = gameSets.first;
    await tester.pumpWidget(MaterialApp(home: GamePlayPage(set: set)));
    await tester.pumpAndSettle();
    for (var i = 0; i < set.questions.length; i++) {
      final q = set.questions[i];
      await tester.tap(find.text('${String.fromCharCode(65 + q.answer)}. ${q.options[q.answer]}'));
      await tester.pumpAndSettle();
      if (i < set.questions.length - 1) {
        await tester.tap(find.text('下一题'));
        await tester.pumpAndSettle();
      }
    }
    // 最后一题答完，按钮文案是「看总成绩」
    await tester.tap(find.text('看总成绩'));
    await tester.pumpAndSettle();
    expect(find.text('本轮成绩'), findsOneWidget);
    expect(find.textContaining('/ ${set.questions.length * kGamePointsPerCorrect} 分'), findsOneWidget);
  });

  testWidgets('滑块题：确认值后给出反馈', (tester) async {
    final sliderSet = gameSets.firstWhere((s) => s.key == 'slider');
    await tester.pumpWidget(MaterialApp(home: GamePlayPage(set: sliderSet)));
    await tester.pumpAndSettle();

    expect(find.byType(Slider), findsOneWidget);
    expect(find.text('确认这个值'), findsOneWidget);
    // 点滑杆中部设置一个值（Slider 支持点击设值），再确认
    final box = tester.renderObject<RenderBox>(find.byType(Slider));
    final mid = box.localToGlobal(Offset(box.size.width / 2, box.size.height / 2));
    await tester.tapAt(mid);
    await tester.pumpAndSettle();
    expect(find.text('确认这个值'), findsOneWidget);
    await tester.tap(find.text('确认这个值'));
    await tester.pumpAndSettle();
    expect(find.textContaining('目标带'), findsOneWidget);
  });

  testWidgets('排序题：点满步骤后可确认并显示正确顺序', (tester) async {
    final orderSet = gameSets.firstWhere((s) => s.key == 'order');
    await tester.pumpWidget(MaterialApp(home: GamePlayPage(set: orderSet)));
    await tester.pumpAndSettle();

    expect(find.textContaining('已选 0/'), findsOneWidget);
    // 按正确顺序点
    final q = orderSet.questions.first;
    for (final idx in q.orderAnswer!) {
      await tester.tap(find.textContaining(q.options[idx]));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.textContaining('确认顺序'));
    await tester.pumpAndSettle();
    expect(find.textContaining('顺序全对'), findsOneWidget);
    expect(find.text('正确顺序：'), findsOneWidget);
  });
}
