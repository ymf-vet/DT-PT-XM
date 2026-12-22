// PetController：档案列表、只增 rev、当前档案、与卡片 pet_id 关联。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/dt.dart';
import 'package:yushi/data/ledger_controller.dart';
import 'package:yushi/data/pet_controller.dart';

void main() {
  const dtParams = {
    'version': 'dt-0.3.0',
    'transition': {
      'dog': {'days_min': 7, 'days_max': 10, 'v_max_pct_per_day': 10},
      'cat': {'days_min': 7, 'days_max': 14, 'v_max_pct_per_day': 8},
    },
    'dog': {
      'size_classes': {
        'small': {'label': '小型犬', 'roles': {'jun': [40, 50], 'chen': [15, 25], 'zuo': [10, 15], 'shi': [0, 5]}, 'dm_pct_bw': [3.5, 5.0], 'meals_per_day': [2, 3]},
        'medium': {'label': '中型犬', 'roles': {'jun': [40, 50], 'chen': [15, 25], 'zuo': [10, 15], 'shi': [0, 5]}, 'dm_pct_bw': [2.5, 3.5], 'meals_per_day': [2, 2]},
        'large': {'label': '大型犬', 'roles': {'jun': [40, 50], 'chen': [15, 25], 'zuo': [10, 15], 'shi': [0, 5]}, 'dm_pct_bw': [2.0, 3.0], 'meals_per_day': [2, 3], 'gdv': {'single_meal_max_pct': 35, 'exercise_gap_min': 60, 'immediate_water_max_ml': 200}},
      }
    },
    'cat': {'roles': {'jun': [45, 55], 'chen': [10, 30], 'zuo': [0, 5], 'shi': [0, 5]}, 'dm_pct_bw': [4, 6], 'meals_per_day': [3, 5], 'hard_limits': {'taurine_mg_per_day_min': 200, 'carbs_pct_dm_max': 10}},
  };

  late Directory tmp;
  late LedgerController ledger;
  late PetController pets;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('yushi_pet_');
    ledger = LedgerController();
    await ledger.init(sqlitePath: '${tmp.path}/ledger.db');
    pets = PetController(ledger);
    await pets.load();
  });

  tearDown(() async {
    try {
      await ledger.close();
    } catch (_) {}
    ledger.dispose();
    pets.dispose();
    for (var i = 0; i < 5 && tmp.existsSync(); i++) {
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  test('初始为空；新建档案后成为当前', () async {
    expect(pets.pets.isEmpty, true);
    expect(pets.current, null);
    final id = await pets.save(species: 'cat', name: '元宝', weightKg: 4.2, ageMonths: 18);
    expect(id, isNotNull);
    expect(pets.pets.length, 1);
    expect(pets.currentId, id);
    expect(pets.nameOf(id), '元宝');
  });

  test('同一 id 再存 → rev 递增（只增不改），列表仍只有一只', () async {
    final id = await pets.save(species: 'cat', name: '元宝', weightKg: 4.2);
    await pets.save(id: id, species: 'cat', name: '元宝', weightKg: 4.6);
    expect(pets.pets.length, 1);
    final cur = pets.current!;
    expect(cur['rev'], 2);
    expect((cur['weight_kg'] as num).toDouble(), 4.6);
    // 底层 pet 表两行都在
    final latest = await ledger.store!.latestPet(id!);
    expect(latest!['rev'], 2);
  });

  test('多只宠物：可切换当前；nameOf 查不到返回 null', () async {
    final a = await pets.save(species: 'cat', name: '元宝');
    final b = await pets.save(species: 'dog', name: '豆豆');
    expect(pets.pets.length, 2);
    expect(pets.currentId, b);
    pets.setCurrent(a);
    expect(pets.currentId, a);
    expect(pets.nameOf(999), null);
    expect(pets.nameOf(null), null);
  });

  test('没名字 → 显示"未命名"；物种缺省 zCluster 正确（猫 Z1.7 / 犬 Z1.6）', () async {
    final id = await pets.save(species: 'cat');
    expect(pets.nameOf(id), '未命名');
    final row = await ledger.store!.latestPet(id!);
    expect(row!['z_cluster'], 'Z1.7');
    final d = await pets.save(species: 'dog');
    expect((await ledger.store!.latestPet(d!))!['z_cluster'], 'Z1.6');
  });

  test('落卡带 pet_id：列表能读回', () async {
    final pid = await pets.save(species: 'cat', name: '元宝', weightKg: 4.0);
    final p = dtCompute(const DtInput(species: 'cat', weightKg: 4.0), dtParams, ts: 5).payload;
    await ledger.saveCard(p, input: {'species': 'cat'}, petId: pid);
    final rows = await ledger.listCards();
    expect(rows.length, 1);
    expect(rows.first['pet_id'], pid);
    expect(pets.nameOf(rows.first['pet_id'] as int?), '元宝');
  });

  test('账本未就绪：save 返回 null，不抛异常', () async {
    final l2 = LedgerController();
    final p2 = PetController(l2);
    expect(await p2.save(species: 'cat', name: 'x'), null);
    p2.dispose();
    l2.dispose();
  });
}
