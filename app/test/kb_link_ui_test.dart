// 知识库 → 药疗表单联动：毒物条目「症状自查 / 问药」带药名跳转，非毒物不显示。
// 分两段验证：详情按钮的显示/回调；FormPage 的 initialDrug 带入药名。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/data/kv_store.dart';
import 'package:yushi/data/ledger_controller.dart';
import 'package:yushi/main.dart';
import 'package:yushi/ui/kb.dart';

Map<String, dynamic> _p(String n) =>
    (jsonDecode(File('../params/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

KbEntry _entry(String id, String cat, String title) => KbEntry(
      id: id,
      cat: cat,
      title: title,
      aliases: const [],
      species: 'cat',
      summary: '测试摘要',
      signs: const ['流涎'],
      redFlags: const ['立即就医'],
      dos: const [],
      donts: const [],
      source: '测试',
      ref: '测试',
    );

void main() {
  final data = KbData(
    version: 'kb-test',
    disclaimer: '科普参考',
    licenseNote: '测试',
    entries: [_entry('poisoning_lily', '毒物', '百合'), _entry('care_basic', '养护', '日常护理')],
  );

  testWidgets('毒物详情出现联动按钮；非毒物详情没有', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(MaterialApp(
      home: KbDetailPage(entry: data.entries.first, data: data, onAskDrug: () => tapped++),
    ));
    await tester.pumpAndSettle();
    expect(find.text('症状自查 / 问药（跳药疗表单）'), findsOneWidget);
    await tester.tap(find.text('症状自查 / 问药（跳药疗表单）'));
    expect(tapped, 1);

    await tester.pumpWidget(MaterialApp(
      home: KbDetailPage(entry: data.entries.last, data: data, onAskDrug: () {}),
    ));
    await tester.pumpAndSettle();
    expect(find.text('症状自查 / 问药（跳药疗表单）'), findsNothing);
  });

  testWidgets('药疗表单 initialDrug：带入知识库条目名称，药名可改', (tester) async {
    final ledger = LedgerController();
    await ledger.init(kv: MemoryKvStore());
    final params = ParamsBundle(_p('dt'), _p('pt'), _p('xm'), 'sha');
    await tester.pumpWidget(MaterialApp(
      home: FormPage(
        module: 'PT',
        params: params,
        ledger: ledger,
        kb: data,
        initialDrug: '百合',
      ),
    ));
    await tester.pumpAndSettle();
    final ctrl = tester.widget<TextField>(find.byType(TextField)).controller;
    expect(ctrl?.text, '百合');
    await tester.enterText(find.byType(TextField), '洋葱');
    await tester.pumpAndSettle();
    expect(ctrl?.text, '洋葱');
    ledger.dispose();
  });
}
