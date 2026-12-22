// 表单带入档案：体重 4.2 必须原样显示（不被滑块刻度吸附）。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/data/kv_store.dart';
import 'package:yushi/data/ledger_controller.dart';
import 'package:yushi/data/pet_controller.dart';
import 'package:yushi/main.dart';

void main() {
  testWidgets('FormPage 带入档案：猫 4.2kg → 显示 4.2 而非 4.6', (tester) async {
    final ledger = LedgerController();
    await ledger.init(kv: MemoryKvStore());
    final pets = PetController(ledger);
    await pets.save(species: 'cat', name: '元宝', weightKg: 4.2, ageMonths: 18);
    await pets.load();
    final params = (await tester.runAsync(() => ParamsBundle.load()))!;

    await tester.pumpWidget(MaterialApp(
      home: FormPage(module: 'PT', params: params, ledger: ledger, pets: pets),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('已带入当前宠物档案'), findsOneWidget);
    // 体重文本 4.2
    expect(find.text('4.2'), findsWidgets);
    expect(find.text('4.6'), findsNothing);

    pets.dispose();
    ledger.dispose();
  });
}
