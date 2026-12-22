// 复查提醒纯函数：三册各自口径 + 红/灰不提醒 + 状态判定 + 上次同药匹配。
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/dt.dart';
import 'package:yushi/core/models.dart';
import 'package:yushi/core/pt.dart';
import 'package:yushi/core/recheck.dart';
import 'package:yushi/core/xm.dart';

Map<String, dynamic> _p(String n) =>
    (jsonDecode(File('../params/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  final dt = _p('dt');
  final pt = _p('pt');
  final xm = _p('xm');
  const day = 86400000;

  group('recheckFor 三册口径', () {
    test('XM 犬 → 21 日（T_micro），猫 → 14 日', () {
      final dog = xmCompute(const XmInput(species: 'dog', weightKg: 20, ageMonths: 24), xm, ts: 1000);
      // 缺 xm 参数包 → 不给节点
      final i1 = recheckFor(dog.payload, {'species': 'dog'});
      final iDog = recheckFor(dog.payload, {'species': 'dog'}, xm: xm);
      expect(iDog, isNotNull);
      expect(iDog!.days, 21);
      expect(iDog.dueAtMs, 1000 + 21 * day);
      expect(iDog.ref.contains('T_micro'), true);

      final cat = xmCompute(const XmInput(species: 'cat', weightKg: 4, ageMonths: 24), xm, ts: 1000);
      final iCat = recheckFor(cat.payload, {'species': 'cat'}, xm: xm);
      expect(iCat!.days, 14);
      expect(i1, isNull); // 缺 xm 参数包 → 不给节点
    });

    test('DT 黄/绿 → 30 日（E.1.4 有效期）', () {
      final y = dtCompute(const DtInput(species: 'cat', weightKg: 4, concern: 'stool'), dt, ts: 5000).payload;
      expect(y.level, VerdictLevel.yellow);
      final i = recheckFor(y, {'species': 'cat'}, dt: dt);
      expect(i!.days, 30);
      expect(i.dueAtMs, 5000 + 30 * day);
      expect(i.ref.contains('E.1.4'), true);
    });

    test('PT 黄 → 1.5 日（0.5×τ治=3 日）', () {
      final c = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '美洛昔康'), pt, ts: 2000);
      expect(c.level, VerdictLevel.yellow);
      final i = recheckFor(c, {'species': 'cat'}, pt: pt);
      expect(i!.days, 1.5);
      expect(i.dueAtMs, 2000 + (1.5 * day).round());
      expect(i.ref.contains('A.5.1'), true);
    });

    test('红卡 / 灰卡不设复查提醒', () {
      final red = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '对乙酰氨基酚'), pt, ts: 2000);
      expect(red.level, VerdictLevel.red);
      expect(recheckFor(red, {'species': 'cat'}, pt: pt), null);

      final gray = ptCompute(const PtInput(species: 'dog', weightKg: 200, drugName: '阿莫西林'), pt, ts: 2000);
      expect(gray.level, VerdictLevel.gray);
      expect(recheckFor(gray, {'species': 'dog'}, pt: pt), null);
    });

    test('PT 绿卡不设提醒（未命中禁忌 ≠ 需要复查）', () {
      final g = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '阿莫西林'), pt, ts: 2000);
      expect(g.level, VerdictLevel.green);
      expect(recheckFor(g, {'species': 'cat'}, pt: pt), null);
    });
  });

  group('状态与文案', () {
    test('overdue / dueSoon(≤3天) / upcoming', () {
      final info = RecheckInfo(dueAtMs: 10 * day, days: 10, ref: 'r', note: 'n');
      expect(recheckStatus(info, 11 * day), RecheckStatus.overdue);
      expect(recheckStatus(info, 8 * day), RecheckStatus.dueSoon);
      expect(recheckStatus(info, 1 * day), RecheckStatus.upcoming);
    });

    test('recheckStatusText / fmtRecheckDate', () {
      final info = RecheckInfo(dueAtMs: 10 * day, days: 10, ref: 'r', note: 'n');
      expect(recheckStatusText(info, 11 * day), contains('已到复查'));
      expect(recheckStatusText(info, 10 * day - 3600000), '今天该复查');
      expect(recheckStatusText(info, 1 * day), contains('天后复查'));
      expect(fmtRecheckDate(0), '1970-01-01');
    });
  });

  group('findLastSameDrug 上次同药', () {
    Map<String, dynamic> row(String id, int ts, {String module = 'PT', String drug = '美洛昔康', int? pet = 1}) => {
          'id': id,
          'ts': ts,
          'module': module,
          'pet_id': pet,
          'input_json': jsonEncode({'drug_name': drug, 'species': 'cat'}),
          'payload_json': '{}',
        };

    test('同宠物同药命中最近一张；不同宠物不串', () {
      final rows = [
        row('PT-2', 200, pet: 1),
        row('PT-1', 100, pet: 1),
        row('PT-3', 300, pet: 2),
      ];
      final hit = findLastSameDrug(rows, petId: 1, drugName: '美洛昔康');
      expect(hit!['id'], 'PT-2');
      expect(findLastSameDrug(rows, petId: 2, drugName: '美洛昔康')!['id'], 'PT-3');
      expect(findLastSameDrug(rows, petId: 3, drugName: '美洛昔康'), null);
      expect(findLastSameDrug(rows, petId: null, drugName: '美洛昔康'), null);
    });

    test('归一：带括号/空格/大小写差异可命中；空药名返回 null', () {
      final rows = [row('PT-1', 100, drug: '美洛昔康（猫用）')];
      expect(findLastSameDrug(rows, petId: 1, drugName: ' 美洛昔康 ') != null, true);
      expect(findLastSameDrug(rows, petId: 1, drugName: ''), null);
      expect(findLastSameDrug(rows, petId: 1, drugName: '（未填）'), null);
    });

    test('非 PT 卡不参与；没有 input_json 的行跳过', () {
      final rows = [
        {'id': 'DT-1', 'ts': 50, 'module': 'DT', 'pet_id': 1, 'input_json': jsonEncode({'drug_name': '美洛昔康'})},
        {'id': 'PT-0', 'ts': 60, 'module': 'PT', 'pet_id': 1, 'input_json': 'not json'},
        row('PT-1', 100, pet: 1),
      ];
      expect(findLastSameDrug(rows, petId: 1, drugName: '美洛昔康')!['id'], 'PT-1');
    });
  });
}
