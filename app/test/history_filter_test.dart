// 历史账本宠物筛选：全部 / 某宠物 / 未关联。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/dt.dart';
import 'package:yushi/data/kv_store.dart';
import 'package:yushi/data/ledger_controller.dart';
import 'package:yushi/data/pet_controller.dart';
import 'package:yushi/ui/history.dart';

void main() {
  final dtParams = (jsonDecode(File('../params/dt.json').readAsStringSync()) as Map).cast<String, dynamic>();

  testWidgets('筛选芯片：全部 3 / 元宝 2 / 豆豆 1 / 未关联 0', (tester) async {
    final ledger = LedgerController();
    await ledger.init(kv: MemoryKvStore());
    final pets = PetController(ledger);
    final a = await pets.save(species: 'cat', name: '元宝', weightKg: 4);
    final b = await pets.save(species: 'dog', name: '豆豆', weightKg: 12);

    // 元宝两张（不同输入），豆豆一张，未关联一张
    await ledger.saveCard(dtCompute(const DtInput(species: 'cat', weightKg: 4.0), dtParams, ts: 1).payload,
        input: {'species': 'cat'}, petId: a);
    await ledger.saveCard(dtCompute(const DtInput(species: 'cat', weightKg: 4.5), dtParams, ts: 2).payload,
        input: {'species': 'cat'}, petId: a);
    await ledger.saveCard(dtCompute(const DtInput(species: 'dog', weightKg: 12.0), dtParams, ts: 3).payload,
        input: {'species': 'dog'}, petId: b);
    await ledger.saveCard(dtCompute(const DtInput(species: 'cat', weightKg: 3.0), dtParams, ts: 4).payload,
        input: {'species': 'cat'});

    await tester.pumpWidget(MaterialApp(home: HistoryPage(ledger: ledger, pets: pets)));
    await tester.pumpAndSettle();

    expect(find.text('全部 4'), findsOneWidget);
    expect(find.text('元宝 2'), findsOneWidget);
    expect(find.text('豆豆 1'), findsOneWidget);
    expect(find.text('未关联 1'), findsOneWidget);

    // 点「元宝 2」→ 列表只剩 2 条（DT 标题以 "DT ·" 开头）
    await tester.tap(find.text('元宝 2'));
    await tester.pumpAndSettle();
    expect(find.textContaining('DT · '), findsNWidgets(2));

    // 点「豆豆 1」→ 1 条
    await tester.tap(find.text('豆豆 1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('DT · '), findsNWidgets(1));

    // 点「未关联 1」→ 1 条
    await tester.tap(find.text('未关联 1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('DT · '), findsNWidgets(1));

    // 点「全部 4」→ 4 条
    await tester.tap(find.text('全部 4'));
    await tester.pumpAndSettle();
    expect(find.textContaining('DT · '), findsNWidgets(4));

    pets.dispose();
    ledger.dispose();
  });
}
