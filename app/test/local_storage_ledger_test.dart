// LocalStorageLedgerStore 测试（用 MemoryKvStore 在 VM 上跑；语义与 SQLite/HTTP 实现一致）。
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/dt.dart';
import 'package:yushi/data/kv_store.dart';
import 'package:yushi/data/ledger_controller.dart';
import 'package:yushi/data/ledger_store.dart';
import 'package:yushi/data/local_storage_ledger_store.dart';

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

  late MemoryKvStore kv;
  late LocalStorageLedgerStore store;

  setUp(() {
    kv = MemoryKvStore();
    store = LocalStorageLedgerStore(kv);
  });

  test('kind 含 localstorage；接口多态可用', () {
    final LedgerStore s = store;
    expect(s.kind.contains('localstorage'), true);
  });

  test('pet：rev 递增只追加', () async {
    final id = await store.addPet(species: 'cat', zCluster: 'Z1.7', name: '元宝', weightKg: 4.1);
    await store.addPet(species: 'cat', zCluster: 'Z1.7', name: '元宝', weightKg: 4.3, id: id);
    final latest = await store.latestPet(id);
    expect((latest!['weight_kg'] as num).toDouble(), 4.3);
    expect(latest['rev'], 2);
    final raw = jsonDecode(kv.getString('yushi:pet:$id')!) as List;
    expect(raw.length, 2);
  });

  test('card：只增，同 id 二次写入抛 LedgerConflictException', () async {
    final p = dtCompute(const DtInput(species: 'cat', weightKg: 4.0), dtParams, ts: 11).payload;
    await store.addCard(p, input: {'species': 'cat'});
    expect((await store.listCards()).length, 1);
    await expectLater(store.addCard(p, input: {'species': 'cat'}), throwsA(isA<LedgerConflictException>()));
    expect((await store.listCards()).length, 1);
  });

  test('listCards 按 ts 倒序；getCard 可读', () async {
    final p1 = dtCompute(const DtInput(species: 'cat', weightKg: 4.0), dtParams, ts: 10).payload;
    final p2 = dtCompute(const DtInput(species: 'cat', weightKg: 5.0), dtParams, ts: 20).payload;
    await store.addCard(p1, input: {});
    await store.addCard(p2, input: {});
    final rows = await store.listCards();
    expect(rows.first['ts'], 20);
    expect((await store.getCard(p1.cardId))!['id'], p1.cardId);
    expect(await store.getCard('nope'), null);
  });

  test('feedback：只增，supersedes 可查', () async {
    await store.addFeedback(cardId: 'C1', observed: '软便好转');
    await store.addFeedback(cardId: 'C1', observed: '体重+0.2', supersedes: 'FB-1');
    final f = await store.listFeedback('C1');
    expect(f.length, 2);
    expect(f.any((e) => e['supersedes'] == 'FB-1'), true);
  });

  test('param_meta：旧版 superseded，active 唯一', () async {
    await store.recordParamVersion('pt-0.3.0', 'sha0');
    await store.recordParamVersion('pt-0.3.1', 'sha1', prev: 'pt-0.3.0');
    expect(await store.activeParamVersion(), 'pt-0.3.1');
    final old = jsonDecode(kv.getString('yushi:param:pt-0.3.0')!) as Map;
    expect(old['status'], 'superseded');
  });

  test('导出 → 新 store 导入往返一致；同卡冲突拒绝', () async {
    final id = await store.addPet(species: 'dog', zCluster: 'Z1.6', name: '豆豆', weightKg: 12);
    final p = dtCompute(const DtInput(species: 'dog', weightKg: 12.0), dtParams, ts: 5).payload;
    await store.addCard(p, petId: id, input: {'species': 'dog'});
    final dump = await store.exportAll();
    expect(dump['format'], 'yushi-ledger');
    expect((dump['tables'] as Map).keys.toSet().containsAll(['pet', 'card', 'feedback', 'param_meta', 'meta']), true);

    final kv2 = MemoryKvStore();
    final s2 = LocalStorageLedgerStore(kv2);
    await s2.importAll(dump);
    expect((await s2.listCards()).length, 1);
    expect((await s2.listPetsLatest()).length, 1);
    await expectLater(s2.importAll(dump), throwsA(isA<LedgerConflictException>()));
  });

  test('LedgerController 注入 KvStore → 走本地账本实现并可落卡/导出', () async {
    final l = LedgerController();
    await l.init(kv: MemoryKvStore());
    expect(l.ready, true);
    expect(l.status.contains('localstorage'), true);
    final p = dtCompute(const DtInput(species: 'cat', weightKg: 4.0), dtParams, ts: 3).payload;
    await l.saveCard(p, input: {'species': 'cat'});
    expect((await l.listCards()).length, 1);
    final j = await l.exportJson();
    expect(j, isNotNull);
    expect(j!.contains('yushi-ledger'), true);
    l.dispose();
  });
}
