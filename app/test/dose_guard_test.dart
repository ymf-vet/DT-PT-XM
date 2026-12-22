// B3 红线：药疗公众卡永不出现剂量文本（全量禁忌表 × 猫犬 × 两种情境）。
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/dose_guard.dart';
import 'package:yushi/core/models.dart';
import 'package:yushi/core/pt.dart';

void main() {
  final pt = (jsonDecode(File('../params/pt.json').readAsStringSync()) as Map).cast<String, dynamic>();

  test('redactDoseText：含剂量分句被删，非剂量分句保留', () {
    expect(redactDoseText('假性醛固酮增多；猫≤0.05 g/kg/日'), '假性醛固酮增多');
    expect(redactDoseText('猫 UGT 缺陷→亚硫酸血红蛋白血症'), '猫 UGT 缺陷→亚硫酸血红蛋白血症');
    expect(redactDoseText('0.05 mg/kg q24h'), kDoseFallbackPublic);
    expect(hasDoseText('每日 200 毫克'), true);
    expect(hasDoseText('猫 UGT 缺陷'), false);
  });

  test('publicDoseText：public 优先；public 缺失则脱敏；都空则兜底', () {
    expect(publicDoseText('只做方向说明', '0.05 mg/kg'), '只做方向说明');
    expect(publicDoseText('', '假性醛固酮增多；猫≤0.05 g/kg/日'), '假性醛固酮增多');
    expect(publicDoseText(null, null), kDoseFallbackPublic);
    // public 自己带剂量也不接受（防御）
    expect(hasDoseText(publicDoseText('0.1 mg/kg', '安全说明')), false);
  });

  test('全量矩阵：禁忌表 + 猫严格限制，猫犬两种情境，卡面均无剂量文本', () {
    final drugs = <String>[];
    for (final c in (pt['contraindications'] as List).cast<Map>()) {
      drugs.add(c['drug'] as String);
      for (final a in (c['aliases'] as List? ?? [])) {
        drugs.add(a.toString());
      }
    }
    for (final k in (pt['cat_strict_limits'] as Map).keys) {
      drugs.add(k.toString());
    }
    var leaks = 0;
    final leaked = <String>[];
    for (final d in drugs) {
      for (final sp in ['dog', 'cat']) {
        for (final sit in ['want_to_ask', 'ingestion']) {
          final c = ptCompute(
              PtInput(species: sp, weightKg: sp == 'cat' ? 4 : 20, drugName: d, situation: sit), pt);
          final j = jsonEncode(c.toJson());
          if (hasDoseText(j)) {
            leaks++;
            leaked.add('$sp/$sit/$d');
          }
        }
      }
    }
    expect(leaks, 0, reason: leaked.take(5).join(', '));
  });

  test('严格限制类：美洛昔康/地塞米松/氯胺酮/甲硝唑 → 黄卡，卡面写"须兽医确认"，不写数字', () {
    for (final d in ['美洛昔康', '地塞米松', '氯胺酮', '甲硝唑']) {
      final c = ptCompute(PtInput(species: 'cat', weightKg: 4, drugName: d), pt);
      expect(c.level, VerdictLevel.yellow, reason: d);
      final txt = jsonEncode(c.toJson());
      expect(hasDoseText(txt), false, reason: d);
      expect(txt.contains('严格限制'), true, reason: d);
    }
  });

  test('细辛/甘草：犬猫卡面不含剂量，但仍给出肾毒性/醛固酮方向', () {
    final x = ptCompute(const PtInput(species: 'dog', weightKg: 20, drugName: '细辛'), pt);
    expect(x.level, VerdictLevel.yellow);
    final xt = jsonEncode(x.toJson());
    expect(hasDoseText(xt), false);
    expect(xt.contains('肾毒性'), true);

    final g = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '甘草'), pt);
    expect(g.level, VerdictLevel.yellow);
    final gt = jsonEncode(g.toJson());
    expect(hasDoseText(gt), false);
    expect(gt.contains('醛固酮'), true);
  });
}
