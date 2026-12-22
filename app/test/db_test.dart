// 数据层测试（SQLite 实现）：append-only、卡不可改、导入冲突拒绝、导出/导入往返、参数版本 active/回滚。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/dt.dart';
import 'package:yushi/data/ledger_store.dart';
import 'package:yushi/data/sqlite_ledger_store.dart';

void main() {
  late Directory tmp;
  late SqliteLedgerStore store;
  const dtParams = {
    'version': 'dt-0.3.0',
    'transition': {
      'dog': {'days_min': 7, 'days_max': 10, 'v_max_pct_per_day': 10},
      'cat': {'days_min': 7, 'days_max': 14, 'v_max_pct_per_day': 8},
    },
    'dog': {
      'size_classes': {
        'small': {
          'label': '小型犬', 'roles': {'jun': [40, 50], 'chen': [15, 25], 'zuo': [10, 15], 'shi': [0, 5]},
          'dm_pct_bw': [3.5, 5.0], 'meals_per_day': [2, 3],
        },
        'medium': {'label': '中型犬', 'roles': {'jun': [40, 50], 'chen': [15, 25], 'zuo': [10, 15], 'shi': [0, 5]}, 'dm_pct_bw': [2.5, 3.5], 'meals_per_day': [2, 2]},
        'large': {'label': '大型犬', 'roles': {'jun': [40, 50], 'chen': [15, 25], 'zuo': [10, 15], 'shi': [0, 5]}, 'dm_pct_bw': [2.0, 3.0], 'meals_per_day': [2, 3], 'gdv': {'single_meal_max_pct': 35, 'exercise_gap_min': 60, 'immediate_water_max_ml': 200}},
      }
    },
    'cat': {'roles': {'jun': [45, 55], 'chen': [10, 30], 'zuo': [0, 5], 'shi': [0, 5]}, 'dm_pct_bw': [4, 6], 'meals_per_day': [3, 5], 'hard_limits': {'taurine_mg_per_day_min': 200, 'carbs_pct_dm_max': 10}},
  };

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('yushi_db_');
    final db = await openSqliteDb('${tmp.path}/ledger.db');
    store = SqliteLedgerStore(db);
  });

  tearDown(() async {
    try {
      await store.close();
    } catch (_) {}
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  test('store.kind == sqlite；接口可多态赋值', () {
    final LedgerStore s = store;
    expect(s.kind, 'sqlite');
  });

  test('pet：rev 递增只增，旧 rev 不删', () async {
    final id = await store.addPet(species: 'cat', zCluster: 'Z1.7', name: '元宝', weightKg: 4.2);
    final pid = await store.addPet(species: 'cat', zCluster: 'Z1.7', name: '元宝', weightKg: 4.5, id: id);
    expect(pid, id);
    final rows = await store.db.query(T.pet, where: 'id=?', whereArgs: [id], orderBy: 'rev ASC');
    expect(rows.length, 2);
    expect(rows[0]['rev'], 1);
    expect(rows[1]['rev'], 2);
    final latest = await store.latestPet(id);
    expect((latest!['weight_kg'] as num).toDouble(), 4.5);
  });

  test('card：只增不改；同 id 再插被拒（LedgerConflictException）', () async {
    final p = dtCompute(const DtInput(species: 'cat', weightKg: 4.0), dtParams, ts: 1000).payload;
    await store.addCard(p, petId: 1, input: {'species': 'cat'});
    expect((await store.listCards()).length, 1);
    await expectLater(
        store.addCard(p, petId: 1, input: {'species': 'cat'}), throwsA(isA<LedgerConflictException>()));
    expect((await store.listCards()).length, 1);
  });

  test('feedback：只增，supersedes 链可查', () async {
    await store.addFeedback(cardId: 'C1', observed: '软便好转', note: '第3天');
    await store.addFeedback(cardId: 'C1', observed: '体重 +0.2kg', supersedes: 'FB-old');
    final rows = await store.listFeedback('C1');
    expect(rows.length, 2);
    expect(rows.any((r) => r['supersedes'] == 'FB-old'), true);
  });

  test('param_meta：active 唯一，旧版 superseded', () async {
    await store.recordParamVersion('pt-0.3.0', 'sha0');
    await store.recordParamVersion('pt-0.3.1', 'sha1', prev: 'pt-0.3.0');
    expect(await store.activeParamVersion(), 'pt-0.3.1');
    final old = await store.db.query(T.paramMeta, where: 'version=?', whereArgs: ['pt-0.3.0']);
    expect(old.first['status'], 'superseded');
  });

  test('导出 → 新库导入往返一致；同卡冲突拒绝覆盖', () async {
    final id = await store.addPet(species: 'dog', zCluster: 'Z1.6', name: '豆豆', weightKg: 12);
    final p = dtCompute(const DtInput(species: 'dog', weightKg: 12.0), dtParams, ts: 2000).payload;
    await store.addCard(p, petId: id, input: {'species': 'dog'});
    final dump = await store.exportAll();

    final tmp2 = await Directory.systemTemp.createTemp('yushi_db2_');
    final db2 = await openSqliteDb('${tmp2.path}/ledger2.db');
    final s2 = SqliteLedgerStore(db2);
    await s2.importAll(dump);
    expect((await s2.listCards()).length, 1);
    expect((await s2.listPetsLatest()).length, 1);

    // 再导入同一份 → 冲突拒绝（不覆盖）
    await expectLater(s2.importAll(dump), throwsA(isA<LedgerConflictException>()));
    await s2.close();
    tmp2.deleteSync(recursive: true);
  });

  // 升级不丢数据：同一数据文件关闭后再打开（模拟升级重装，用户数据目录保留），
  // onUpgrade 只增不删、CREATE TABLE 只在新建时执行，已有宠物与卡片必须完好。
  test('升级重开同一数据文件：宠物档案与卡片都保留（不被覆盖/清空）', () async {
    final id = await store.addPet(
        species: 'cat', zCluster: 'Z1.7', name: '橘子', weightKg: 4.0, food: '全价猫粮');
    final p = dtCompute(const DtInput(species: 'cat', weightKg: 4.0), dtParams, ts: 3000).payload;
    await store.addCard(p, petId: id, input: {'species': 'cat'});
    final dbPath = '${tmp.path}/ledger.db';
    await store.close();

    // 重新打开同一路径 = 新版本 App 首次启动读旧库
    final db2 = await openSqliteDb(dbPath);
    final s2 = SqliteLedgerStore(db2);
    final pets = await s2.listPetsLatest();
    final cards = await s2.listCards();
    expect(pets.length, 1);
    expect(pets.first['name'], '橘子');
    expect((pets.first['weight_kg'] as num).toDouble(), 4.0);
    expect(cards.length, 1);
    // 重开后再编辑，rev 接着旧值递增而不是从 1 重来
    final again = await s2.addPet(
        species: 'cat', zCluster: 'Z1.7', name: '橘子', weightKg: 4.3, id: id);
    expect(again, id);
    final rows = await s2.db.query(T.pet, where: 'id=?', whereArgs: [id], orderBy: 'rev ASC');
    expect(rows.length, 2);
    expect(rows[1]['rev'], 2);
    await s2.close();
  });
}
