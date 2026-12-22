// 复查提醒 UI：首页提醒条（有到期卡才出现）+ 复查页列表 + 卡片底部建议复查行。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/pt.dart';
import 'package:yushi/core/recheck.dart';
import 'package:yushi/data/kv_store.dart';
import 'package:yushi/data/ledger_controller.dart';
import 'package:yushi/data/pet_controller.dart';
import 'package:yushi/ui/card.dart';
import 'package:yushi/ui/recheck.dart';

Map<String, dynamic> _p(String n) =>
    (jsonDecode(File('../params/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  final dt = _p('dt');
  final pt = _p('pt');
  final xm = _p('xm');

  testWidgets('复查页：黄卡有复查条目；红卡不出现', (tester) async {
    final ledger = LedgerController();
    await ledger.init(kv: MemoryKvStore());
    final pets = PetController(ledger);
    await pets.load();

    final yellow = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '美洛昔康'), pt, ts: 1000);
    final red = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '对乙酰氨基酚'), pt, ts: 1000);
    await ledger.saveCard(yellow, input: {'drug_name': '美洛昔康', 'species': 'cat'});
    await ledger.saveCard(red, input: {'drug_name': '对乙酰氨基酚', 'species': 'cat'});

    await tester.pumpWidget(MaterialApp(
      home: RecheckPage(ledger: ledger, pets: pets, dt: dt, pt: pt, xm: xm, nowMs: 1000),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('PT · '), findsOneWidget); // 只有黄卡
    expect(find.textContaining('建议复查') , findsNothing); // 页面上不是卡面
    expect(find.textContaining('美洛昔康'), findsNothing); // headline 里不一定有药名，只查条数
    expect(find.byType(Card), findsWidgets);

    pets.dispose();
    ledger.dispose();
  });

  testWidgets('复查页空态：没有可提醒的卡时给说明', (tester) async {
    final ledger = LedgerController();
    await ledger.init(kv: MemoryKvStore());
    await tester.pumpWidget(MaterialApp(
      home: RecheckPage(ledger: ledger, dt: dt, pt: pt, xm: xm, nowMs: 1000),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('还没有需要复查的卡'), findsOneWidget);
    ledger.dispose();
  });

  testWidgets('RecheckBanner：有到期卡显示数量；没有则不渲染', (tester) async {
    final ledger = LedgerController();
    await ledger.init(kv: MemoryKvStore());
    // 没有卡 → 不显示
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RecheckBanner(ledger: ledger, dt: dt, pt: pt, xm: xm, nowMs: 1000),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('复查提醒'), findsNothing);

    // 落一张黄卡，把 now 设到 3 天后 → 已到期
    final yellow = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '美洛昔康'), pt, ts: 1000);
    await ledger.saveCard(yellow, input: {'drug_name': '美洛昔康', 'species': 'cat'});
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RecheckBanner(ledger: ledger, dt: dt, pt: pt, xm: xm, nowMs: 1000 + 3 * 86400000),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('复查提醒（1）'), findsOneWidget);
    expect(find.textContaining('1 张已到复查'), findsOneWidget);
    ledger.dispose();
  });

  testWidgets('CardView 传入 recheck 时显示"建议复查：日期"', (tester) async {
    final c = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '美洛昔康'), pt, ts: 0);
    final info = recheckFor(c, {'species': 'cat'}, pt: pt)!;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: CardView(payload: c, recheck: info, nowMs: 0)),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('建议复查：1970-01-02'), findsOneWidget);
    expect(find.textContaining('08-药疗 A.5.1'), findsOneWidget);
  });
}
