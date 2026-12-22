// 表单新增字段（季节/妊娠/关切/训练用途/泌乳等）→ 出卡 → 「重算校验」回放哈希一致。
// 覆盖 _compute 与 CardPage._replay 对新字段的同步，防止回放不一致。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/data/kv_store.dart';
import 'package:yushi/data/ledger_controller.dart';
import 'package:yushi/main.dart';

Map<String, dynamic> _p(String n) =>
    (jsonDecode(File('../params/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

Future<void> _tapText(WidgetTester tester, String text) async {
  final f = find.text(text);
  await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _replayOk(WidgetTester tester) async {
  final f = find.text('重算校验');
  await tester.scrollUntilVisible(f, 250, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
  expect(find.textContaining('回放一致'), findsOneWidget);
}

void main() {
  testWidgets('DT：选季节/肾病/妊娠 → 出卡 → 回放一致', (tester) async {
    final ledger = LedgerController();
    await ledger.init(kv: MemoryKvStore());
    final params = ParamsBundle(_p('dt'), _p('pt'), _p('xm'), 'sha');
    await tester.pumpWidget(MaterialApp(
      home: FormPage(module: 'DT', params: params, ledger: ledger),
    ));
    await tester.pumpAndSettle();

    await _tapText(tester, '冬');
    await _tapText(tester, '肾病（猫）');
    await _tapText(tester, '妊娠期（犬/猫）');
    await _tapText(tester, '生成卡片');

    expect(find.textContaining('结果 · DT'), findsOneWidget);
    await _replayOk(tester);

    ledger.dispose();
  });

  testWidgets('XM：选竞技用途/夏/泌乳 → 出卡 → 回放一致', (tester) async {
    final ledger = LedgerController();
    await ledger.init(kv: MemoryKvStore());
    final params = ParamsBundle(_p('dt'), _p('pt'), _p('xm'), 'sha');
    await tester.pumpWidget(MaterialApp(
      home: FormPage(module: 'XM', params: params, ledger: ledger),
    ));
    await tester.pumpAndSettle();

    await _tapText(tester, '竞技/展示');
    await _tapText(tester, '夏');
    await _tapText(tester, '泌乳期（G03）');
    await _tapText(tester, '生成卡片');

    expect(find.textContaining('结果 · XM'), findsOneWidget);
    await _replayOk(tester);

    ledger.dispose();
  });
}
