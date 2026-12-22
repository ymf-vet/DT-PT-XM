// 药表单「上次同药结论」条：同宠物同药历史卡存在时出现，点"用上次条件重算"回填并出卡。
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/pt.dart';
import 'package:yushi/data/kv_store.dart';
import 'package:yushi/data/ledger_controller.dart';
import 'package:yushi/data/pet_controller.dart';
import 'package:yushi/main.dart';

Map<String, dynamic> _p(String n) =>
    (jsonDecode(File('../params/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  testWidgets('药表单：输入美洛昔康 → 出现上次同药结论条；点重算进入结果页', (tester) async {
    final ledger = LedgerController();
    await ledger.init(kv: MemoryKvStore());
    final pets = PetController(ledger);
    final pid = await pets.save(species: 'cat', name: '元宝', weightKg: 4);
    await pets.load();

    // 先落一张历史卡（同一只宠物，美洛昔康，误食场景）
    final hist = ptCompute(
        const PtInput(species: 'cat', weightKg: 4, drugName: '美洛昔康', situation: 'ingestion'), _p('pt'),
        ts: 1700000000000);
    await ledger.saveCard(hist, input: {'drug_name': '美洛昔康', 'species': 'cat', 'situation': 'ingestion'}, petId: pid);

    final params = ParamsBundle(_p('dt'), _p('pt'), _p('xm'), 'sha');
    await tester.pumpWidget(MaterialApp(
      home: FormPage(module: 'PT', params: params, ledger: ledger, pets: pets),
    ));
    await tester.pumpAndSettle();

    // 输入药名
    await tester.enterText(find.byType(TextField).first, '美洛昔康');
    await tester.pumpAndSettle();

    expect(find.textContaining('上次同药结论'), findsOneWidget);
    expect(find.textContaining('YELLOW'), findsOneWidget);
    expect(find.textContaining('看上次卡面'), findsOneWidget);
    expect(find.textContaining('用上次条件重算'), findsOneWidget);

    // 点重算 → 进入结果页（先滚到可见）
    await tester.ensureVisible(find.textContaining('用上次条件重算'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('用上次条件重算'));
    await tester.pumpAndSettle();
    expect(find.textContaining('结果 · PT'), findsOneWidget);

    pets.dispose();
    ledger.dispose();
  });

  testWidgets('药表单：别的宠物有同药历史 → 不显示（不串宠物）', (tester) async {
    final ledger = LedgerController();
    await ledger.init(kv: MemoryKvStore());
    final pets = PetController(ledger);
    final a = await pets.save(species: 'cat', name: '元宝', weightKg: 4);
    final b = await pets.save(species: 'cat', name: '豆豆', weightKg: 4);
    await pets.load();
    pets.setCurrent(a);
    final hist = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '美洛昔康'), _p('pt'), ts: 1000);
    await ledger.saveCard(hist, input: {'drug_name': '美洛昔康'}, petId: b); // 记在豆豆名下

    final params = ParamsBundle(_p('dt'), _p('pt'), _p('xm'), 'sha');
    await tester.pumpWidget(MaterialApp(
      home: FormPage(module: 'PT', params: params, ledger: ledger, pets: pets),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '美洛昔康');
    await tester.pumpAndSettle();
    expect(find.textContaining('上次同药结论'), findsNothing);

    pets.dispose();
    ledger.dispose();
  });
}
