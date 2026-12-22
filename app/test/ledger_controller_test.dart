// LedgerController 与 CardPayload.fromJson 测试：落卡、反馈、导出/导入、卡面还原。
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/dt.dart';
import 'package:yushi/core/models.dart';
import 'package:yushi/data/ledger_controller.dart';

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

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('yushi_ctrl_');
    ledger = LedgerController();
    await ledger.init(sqlitePath: '${tmp.path}/ledger.db');
  });

  tearDown(() async {
    // 先等 SQLite 句柄释放，再删临时目录（Windows 上 close 是异步的）
    try {
      await ledger.store?.close();
    } catch (_) {}
    ledger.dispose();
    for (var i = 0; i < 5 && tmp.existsSync(); i++) {
      try {
        tmp.deleteSync(recursive: true);
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  test('init：SQLite ready + kind 状态', () {
    expect(ledger.ready, true);
    expect(ledger.status.contains('sqlite'), true);
  });

  test('saveCard 落卡；listCards 可读；同卡重复保存不抛异常', () async {
    final p = dtCompute(const DtInput(species: 'cat', weightKg: 4.0), dtParams, ts: 1000).payload;
    await ledger.saveCard(p, input: {'species': 'cat'});
    await ledger.saveCard(p, input: {'species': 'cat'}); // 冲突被内部吞掉
    final rows = await ledger.listCards();
    expect(rows.length, 1);
    expect(rows.first['id'], p.cardId);
  });

  test('addFeedback 落库并可查（supersedes）', () async {
    final p = dtCompute(const DtInput(species: 'cat', weightKg: 4.0), dtParams, ts: 1).payload;
    await ledger.saveCard(p, input: {});
    await ledger.addFeedback(cardId: p.cardId, observed: '精神好');
    await ledger.addFeedback(cardId: p.cardId, observed: '体重+0.1', supersedes: 'FB-1');
    final f = await ledger.listFeedback(p.cardId);
    expect(f.length, 2);
    expect(f.any((e) => e['supersedes'] == 'FB-1'), true);
  });

  test('exportJson → importJson 往返（新 controller）', () async {
    final p = dtCompute(const DtInput(species: 'dog', weightKg: 12.0), dtParams, ts: 2).payload;
    await ledger.saveCard(p, input: {'species': 'dog'});
    final json = await ledger.exportJson();
    expect(json, isNotNull);

    final tmp2 = await Directory.systemTemp.createTemp('yushi_ctrl2_');
    final l2 = LedgerController();
    await l2.init(sqlitePath: '${tmp2.path}/ledger2.db');
    final ok = await l2.importJson(json!);
    expect(ok, true);
    expect((await l2.listCards()).length, 1);
    await l2.close();
    l2.dispose();
    for (var i = 0; i < 5 && tmp2.existsSync(); i++) {
      try {
        tmp2.deleteSync(recursive: true);
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  test('CardPayload.fromJson 还原与 toJson 字段一致（卡面只读还原）', () {
    final p = dtCompute(const DtInput(species: 'cat', weightKg: 4.0, concern: 'stool'), dtParams, ts: 7).payload;
    final back = CardPayload.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(back.module, p.module);
    expect(back.cardId, p.cardId);
    expect(back.ts, p.ts);
    expect(back.level, p.level);
    expect(back.headline, p.headline);
    expect(back.redlines, p.redlines);
    expect(back.actions.length, p.actions.length);
    expect(back.actions.first.doThis, p.actions.first.doThis);
    expect(back.basis.length, p.basis.length);
    expect(back.basis.first.ref, p.basis.first.ref);
    expect(back.kernelVersion, p.kernelVersion);
    expect(back.payloadHash, p.payloadHash);
    expect(back.gates, p.gates);
  });
}
