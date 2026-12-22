// 卡面 UI 层 B3：美洛昔康黄卡不出现剂量数字，只出现"严格限制/兽医"。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/dose_guard.dart';
import 'package:yushi/core/pt.dart';
import 'package:yushi/ui/card.dart';

void main() {
  final pt = (jsonDecode(File('../params/pt.json').readAsStringSync()) as Map).cast<String, dynamic>();

  testWidgets('CardView：猫 + 美洛昔康 黄卡，展开依据后也无 mg/kg 文本', (tester) async {
    final c = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '美洛昔康'), pt);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: CardView(payload: c))));
    await tester.pumpAndSettle();

    // 黄卡结论
    expect(find.textContaining('慎用'), findsWidgets);

    // 展开"依据"
    await tester.tap(find.textContaining('依据（点开'));
    await tester.pumpAndSettle();

    // 整个页面文本不含剂量
    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .join('\n');
    expect(hasDoseText(texts), false, reason: texts);
    expect(texts.contains('严格限制'), true);
  });
}
