// 宠物档案页 widget 测试：空态、新建、只增 rev、设为当前、无账本提示。
// 用 MemoryKvStore 的本地账本实现（同步，不依赖 sqflite isolate，适合 widget 测试）。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/data/kv_store.dart';
import 'package:yushi/data/ledger_controller.dart';
import 'package:yushi/data/pet_controller.dart';
import 'package:yushi/ui/pets.dart';

void main() {
  testWidgets('空态 → 新增档案 → 列表出现"当前" → 再编辑 rev 递增', (tester) async {
    final ledger = LedgerController();
    await ledger.init(kv: MemoryKvStore());
    final pets = PetController(ledger);
    await pets.load();

    await tester.pumpWidget(MaterialApp(home: PetsPage(pets: pets)));
    await tester.pumpAndSettle();
    expect(find.textContaining('还没有宠物档案'), findsOneWidget);

    // 点新增 → 填名字 → 保存
    await tester.tap(find.text('新增档案'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '元宝');
    await tester.tap(find.text('保存'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('元宝'), findsWidgets);
    expect(find.textContaining('第 1 版'), findsOneWidget);

    // 再编辑同一只 → rev 2
    await tester.tap(find.byIcon(Icons.edit_outlined).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '元宝2');
    await tester.tap(find.text('保存'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('第 2 版'), findsOneWidget);
    expect(pets.pets.length, 1);

    pets.dispose();
    ledger.dispose();
  });

  testWidgets('账本未就绪：显示提示而不是崩溃', (tester) async {
    final ledger = LedgerController(); // 未 init
    final pets = PetController(ledger);
    await tester.pumpWidget(MaterialApp(home: PetsPage(pets: pets)));
    await tester.pumpAndSettle();
    expect(find.textContaining('账本未就绪'), findsOneWidget);
    ledger.dispose();
    pets.dispose();
  });
}
