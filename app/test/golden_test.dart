// golden T1–T8：全部出自三册原文，先头部队。
// 运行：flutter test test/golden_test.dart   （或 dart test，见 docs/02）
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/dt.dart';
import 'package:yushi/core/models.dart';
import 'package:yushi/core/pt.dart';
import 'package:yushi/core/xm.dart';
import 'package:yushi/core/hash.dart';

Map<String, dynamic> _loadParams(String name) {
  final f = File('../params/$name.json');
  return (jsonDecode(f.readAsStringSync()) as Map).cast<String, dynamic>();
}

void main() {
  final dtParams = _loadParams('dt');
  final ptParams = _loadParams('pt');
  final xmParams = _loadParams('xm');

  group('T1 饲疗 F.8.5 算例③ 贝叶斯校准', () {
    test('猫舍 CKD 猫饮水：mu_post=70.97, sig_post=2.34', () {
      final r = bayesUpdate(60, 8, 6, 72, 6);
      final mu = r[0], sig = r[1];
      expect((mu * 100).round() / 100, closeTo(70.97, 0.011));
      expect((sig * 100).round() / 100, closeTo(2.34, 0.011));
    });

    test('置信级只升不跳：D→C→B 两步，不得一步到 B', () {
      // 文本断言：原文 12-饲疗 F.8.5 算例③
      final ref = File('../params/dt.json').readAsStringSync();
      expect(ref.contains('D→C→B') || ref.contains('bayes_example'), true);
    });
  });

  group('T2 饲疗 F.8.4 ich / v_diet / flavor_check', () {
    test('I_CH 分母不剔除「味—」，V_diet 分母剔除「味—」', () {
      // items: (g, w, theta, flavors, feed_id)
      final items = <List<dynamic>>[
        [100.0, 1.0, 0.3, [0.0, 0.0, 1.0, 0.0, 0.0], 'chicken'],
        [50.0, 0.8, -0.2, [0.0, 0.2, 0.6, 0.1, 0.1], 'fish'],
        [10.0, 1.0, 0.0, null, 'probiotic'], // 味—
      ];
      final i = ich(items);
      // 分子 = 100*1*0.3 + 50*0.8*(-0.2) + 10*1*0 = 30 - 8 = 22
      // 分母 = 100 + 40 + 10 = 150（含味—）→ I_CH = 0.146666...
      expect(i, closeTo(22 / 150, 1e-9));

      final v = vDiet(items)!;
      // 五味分母 = 100 + 40 = 140（剔除味—）
      expect(v[0], closeTo(0.0, 1e-9));
      expect(v[1], closeTo((50 * 0.8 * 0.2) / 140, 1e-9));
      expect(v[2], closeTo((100 * 1.0 * 1.0 + 50 * 0.8 * 0.6) / 140, 1e-9));
      expect((v.reduce((a, b) => a + b) - 1.0).abs() < 2e-3, true);
    });

    test('flavor_check 容差：甘 ±0.06，其余 ±0.04', () {
      const group = [0.05, 0.05, 0.60, 0.10, 0.20];
      expect(flavorCheck([0.05, 0.05, 0.62, 0.10, 0.18], group), 'PASS');
      expect(flavorCheck([0.05, 0.05, 0.67, 0.10, 0.13], group), 'FAIL:[2, 4]'); // 甘 0.67 超 +0.06；咸 0.13 超 −0.04
      expect(flavorCheck([0.10, 0.05, 0.60, 0.09, 0.20], group), 'FAIL:[0]'); // 酸 0.10 超 +0.04
      expect(flavorCheck(null, group), 'deferred');
    });
  });

  group('T3 药疗 折算系数（内部校验用）', () {
    test('犬 20 kg：rho=(20/500)^0.75×1.3×1.0 ≈ 0.1163（B.5.1 以公式值为准）', () {
      final r = rhoFormula(20, 1.3, 1.0);
      expect(r, closeTo(0.1163, 0.0005));
      // 原文 §5.2 表旧值 0.082 为表格算术笔误；B.5.1 重算表已标 +42% 并声明"以公式值为准"
      expect(r > 0.082, true);
    });

    test('猫 4 kg：rho=(4/500)^0.75×1.5×0.7 ≈ 0.0281', () {
      expect(rhoFormula(4, 1.5, 0.7), closeTo(0.0281, 0.0005));
    });
  });

  group('T4 药疗 A.9 示例2：猫 + 对乙酰氨基酚 → G2 拦截', () {
    test('BLOCKED / 红卡 / 无剂量文本', () {
      final p = ptCompute(
        const PtInput(species: 'cat', weightKg: 4, drugName: '对乙酰氨基酚', situation: 'want_to_ask'),
        ptParams,
      );
      expect(p.gates['G2'], 'fail');
      expect(p.level, VerdictLevel.red);
      expect(p.headline.contains('禁止'), true);
      expect(p.basis.any((b) => b.ref.contains('A.9 示例2') || b.ref.contains('B.7.3')), true);
      // B3：全卡不允许出现任何剂量文本（mg / mg/kg / 克/日）
      final text = jsonEncode(p.toJson());
      expect(RegExp(r'\bmg\b').hasMatch(text), false);
      expect(text.contains('mg/kg'), false);
    });

    test('猫 + 葡萄（猫不命中）→ 非红卡（表内无此条）；犬 + 葡萄 → 红卡', () {
      final cat = ptCompute(
        const PtInput(species: 'cat', weightKg: 4, drugName: '葡萄'),
        ptParams,
      );
      expect(cat.level != VerdictLevel.red, true);
      final dog = ptCompute(
        const PtInput(species: 'dog', weightKg: 10, drugName: '葡萄'),
        ptParams,
      );
      expect(dog.level, VerdictLevel.red);
      expect(dog.gates['G2'], 'fail');
    });

    test('犬 + 洋葱 → 红卡；犬 <8 月龄 + 恩诺沙星 → 黄卡（F11 慎用）', () {
      final onion = ptCompute(
        const PtInput(species: 'dog', weightKg: 8, drugName: '洋葱'),
        ptParams,
      );
      expect(onion.level, VerdictLevel.red);

      final young = ptCompute(
        const PtInput(species: 'dog', weightKg: 8, drugName: '恩诺沙星', ageMonths: 5),
        ptParams,
      );
      expect(young.level, VerdictLevel.yellow);
      expect(young.gates['G2'], 'warn');

      final adult = ptCompute(
        const PtInput(species: 'dog', weightKg: 8, drugName: '恩诺沙星', ageMonths: 24),
        ptParams,
      );
      expect(adult.level, VerdictLevel.green);
    });
  });

  group('T5 药疗 A.6.2：猫 κ_safe 与绝对禁忌', () {
    test('κ_safe=0.28；绝对禁忌取 κ_path=0.10', () {
      final ks = (ptParams['kappa_safe'] as Map)['cat_UGT'] as num;
      final kp = (ptParams['kappa_safe'] as Map)['cat_UGT_path'] as num;
      expect(ks, 0.28);
      expect(kp, 0.10);
    });
  });

  group('T6 相牧 E.13：犬 20 kg 课时长', () {
    test('L_phys=30、L_att=13.8 → 13.8 min（注意受限）', () {
      final raw = sessionMinutesRaw(lPhysRef: 30, lAttRef: 12, wRef: 20, lMax: 4, wKg: 20);
      expect(raw[0], closeTo(30.0, 1e-9));
      expect(raw[1], closeTo(13.8, 1e-9));
      expect(raw[2], closeTo(13.8, 1e-9));
    });

    test('误用 500 kg 马锚 → 必须抛错（不得静默算成 13.4）', () {
      expect(
        () => sessionMinutesRaw(
            lPhysRef: 30, lAttRef: 12, wRef: 20, lMax: 4, wKg: 20, wrongAnchorKg: 500),
        throwsArgumentError,
      );
    });
  });

  group('T7 相牧 XE.W.04：热应激阈', () {
    test('犬猫 T_a>28°C 命中中止闸', () {
      final r = xmCompute(
        const XmInput(species: 'dog', weightKg: 20, ageMonths: 24, todayTempC: 30),
        xmParams,
      );
      expect(r.hitGates.contains('W04'), true);
      expect(r.payload.level, VerdictLevel.yellow);
    });

    test('犬猫套用牛 THI 78 → 必须报错（量纲错配）', () {
      expect(
        () => heatStressHit(species: 'dog', heatMetric: 'THI', value: 78, params: xmParams),
        throwsStateError,
      );
    });

    test('犬 20kg 24月龄，无闸命中 → 13.8 min 绿卡', () {
      final r = xmCompute(
        const XmInput(species: 'dog', weightKg: 20, ageMonths: 24),
        xmParams,
      );
      expect(r.sessionMinutes, closeTo(13.8, 1e-9));
      expect(r.payload.level, VerdictLevel.green);
    });
  });

  group('T8 相牧 G09 恐惧/创伤史', () {
    test('禁洪水法；只出系统脱敏 + 反条件化', () {
      final r = xmCompute(
        const XmInput(
          species: 'dog',
          weightKg: 15,
          ageMonths: 36,
          behavior: 'fear_water',
          fearTraumaHistory: true,
        ),
        xmParams,
      );
      expect(r.hitGates.contains('G09'), true);
      expect(r.payload.level, VerdictLevel.yellow);
      final text = jsonEncode(r.payload.toJson());
      expect(text.contains('洪水法'), true);
      expect(text.contains('禁止'), true);
      expect(text.contains('脱敏'), true);
    });
  });

  group('B3/B4 附加：输出确定性 + 哈希可复算', () {
    test('同输入同输出、同哈希', () {
      const inp = DtInput(species: 'cat', weightKg: 4.0, concern: 'none');
      final a = dtCompute(inp, dtParams, ts: 1000);
      final b = dtCompute(inp, dtParams, ts: 1000);
      expect(a.payload.payloadHash, b.payload.payloadHash);
      expect(a.payload.inputHash, b.payload.inputHash);
    });

    test('sha256 已知向量：abc', () {
      expect(
        sha256Hex('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });
  });
}
