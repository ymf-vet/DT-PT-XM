// 知识库页面：列表渲染、搜索过滤、点开详情、分类筛选。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/ui/kb.dart';

KbData _data() {
  final j = (jsonDecode(File('assets/kb/kb.json').readAsStringSync()) as Map).cast<String, dynamic>();
  return KbData(
    version: j['version'] as String? ?? 'kb-0.0.0',
    disclaimer: j['disclaimer'] as String? ?? '',
    licenseNote: j['license_note'] as String? ?? '',
    entries: ((j['entries'] as List?) ?? const [])
        .map((e) => KbEntry.fromJson((e as Map).cast<String, dynamic>()))
        .toList(),
  );
}

void main() {
  testWidgets('KbPage：显示条数、搜索"巧克力"过滤、点开详情', (tester) async {
    final data = _data();
    await tester.pumpWidget(MaterialApp(home: KbPage(data: data)));
    await tester.pumpAndSettle();

    expect(find.textContaining('养宠知识库 · ${data.entries.length} 条'), findsOneWidget);

    // 搜索巧克力（条目多，先过滤再断言可见性）
    await tester.enterText(find.byType(TextField).first, '巧克力');
    await tester.pumpAndSettle();
    expect(find.text('巧克力 / 可可碱'), findsWidgets);

    // 换关键词搜猫瘟
    await tester.enterText(find.byType(TextField).first, '猫瘟');
    await tester.pumpAndSettle();
    expect(find.textContaining('猫瘟'), findsWidgets);
    expect(find.text('巧克力 / 可可碱'), findsNothing);

    // 点开详情（点列表条目，不是搜索框提示）
    await tester.tap(find.text('猫瘟（猫泛白细胞减少症 FPV）'));
    await tester.pumpAndSettle();
    expect(find.textContaining('猫瘟'), findsWidgets);
    // 详情页内容较长：滚到「常见表现」与「来源」
    await tester.scrollUntilVisible(find.textContaining('常见表现'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('常见表现'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('来源：'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('来源：'), findsOneWidget);
  });

  testWidgets('KbPage：分类芯片筛选（毒物）', (tester) async {
    final data = _data();
    await tester.pumpWidget(MaterialApp(home: KbPage(data: data)));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('毒物 ').first);
    await tester.pumpAndSettle();
    // 毒物分类有 48 条，先搜关键词定位
    await tester.enterText(find.byType(TextField).first, '巧克力');
    await tester.pumpAndSettle();
    expect(find.text('巧克力 / 可可碱'), findsWidgets);
    expect(find.text('猫瘟（猫泛白细胞减少症 FPV）'), findsNothing);
  });

  testWidgets('KbDetailPage：红线块/可以做的/不要做/来源 都渲染', (tester) async {
    final data = _data();
    final e = data.entries.firstWhere((x) => x.id == 'chocolate');
    await tester.pumpWidget(MaterialApp(home: KbDetailPage(entry: e, data: data)));
    await tester.pumpAndSettle();
    expect(find.text('巧克力 / 可可碱'), findsWidgets);
    await tester.scrollUntilVisible(find.text('不要做'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('立刻就医 / 红线'), findsOneWidget);
    expect(find.text('现在可以做的'), findsOneWidget);
    expect(find.text('不要做'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('来源：维基百科'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('来源：维基百科'), findsOneWidget);
  });
}
