// #check 自检页：在 App 内一键跑 T1–T8（与 tests/golden 同源断言）。

import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/dose_guard.dart';
import '../core/dt.dart';
import '../core/hash.dart';
import '../core/models.dart';
import '../core/pt.dart';
import '../core/xm.dart';
import '../main.dart' show ParamsBundle;

class CheckItem {
  final String id;
  final String title;
  final bool pass;
  final String detail;
  const CheckItem(this.id, this.title, this.pass, this.detail);
}

List<CheckItem> runAllChecks(ParamsBundle p) {
  final out = <CheckItem>[];
  bool near(num a, num b, [num eps = 1e-3]) => (a - b).abs() <= eps;

  // T1
  final b = bayesUpdate(60, 8, 6, 72, 6);
  out.add(CheckItem('T1', '饲疗 F.8.5 贝叶斯：70.97 / 2.34',
      near(b[0], 70.97, 0.011) && near(b[1], 2.34, 0.011), 'mu=${b[0].toStringAsFixed(2)} sig=${b[1].toStringAsFixed(2)}'));

  // T2
  final items = <List<dynamic>>[
    [100.0, 1.0, 0.3, [0.0, 0.0, 1.0, 0.0, 0.0], 'chicken'],
    [50.0, 0.8, -0.2, [0.0, 0.2, 0.6, 0.1, 0.1], 'fish'],
    [10.0, 1.0, 0.0, null, 'probiotic'],
  ];
  final v = vDiet(items)!;
  out.add(CheckItem('T2', '饲疗 F.8.4 I_CH / V_diet / 容差',
      near(ich(items), 22 / 150, 1e-9) && near(v.reduce((a, b) => a + b), 1.0, 2e-3),
      'I_CH=${ich(items).toStringAsFixed(4)} Σv=${v.reduce((a, b) => a + b).toStringAsFixed(4)}'));

  // T3
  final rDog = rhoFormula(20, 1.3, 1.0);
  out.add(CheckItem('T3', '药疗 B.5.1 犬 20kg ρ≈0.1163', near(rDog, 0.1163, 0.001), rDog.toStringAsFixed(4)));

  // T4
  final pc = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '对乙酰氨基酚'), p.pt);
  final noDose = !RegExp(r'\bmg\b').hasMatch(jsonEncode(pc.toJson()));
  out.add(CheckItem('T4', '药疗 猫+对乙酰氨基酚 G2 拦截/红卡/无剂量',
      pc.gates['G2'] == 'fail' && pc.level == VerdictLevel.red && noDose,
      '${pc.gates['G2']} · ${verdictName(pc.level)}'));

  // T5
  final ks = (p.pt['kappa_safe'] as Map)['cat_UGT'];
  final kp = (p.pt['kappa_safe'] as Map)['cat_UGT_path'];
  out.add(CheckItem('T5', '药疗 猫 κ_safe=0.28 κ_path=0.10', ks == 0.28 && kp == 0.10, '$ks / $kp'));

  // T6
  var ok6 = false;
  var okWrong = false;
  try {
    final r = sessionMinutesRaw(lPhysRef: 30, lAttRef: 12, wRef: 20, lMax: 4, wKg: 20);
    ok6 = near(r[1], 13.8);
  } catch (_) {}
  try {
    sessionMinutesRaw(lPhysRef: 30, lAttRef: 12, wRef: 20, lMax: 4, wKg: 20, wrongAnchorKg: 500);
  } catch (_) {
    okWrong = true;
  }
  out.add(CheckItem('T6', '相牧 犬 20kg 课时长 13.8 min；误用马锚报错', ok6 && okWrong, 'phys=30 att=13.8'));

  // T7
  final hot = xmCompute(const XmInput(species: 'dog', weightKg: 20, ageMonths: 24, todayTempC: 30), p.xm);
  var thiErr = false;
  try {
    heatStressHit(species: 'dog', heatMetric: 'THI', value: 78, params: p.xm);
  } catch (_) {
    thiErr = true;
  }
  out.add(CheckItem('T7', '相牧 热应激 T_a>28°C；牛 THI 量纲错配报错',
      hot.hitGates.contains('W04') && thiErr, 'W04=${hot.hitGates.contains('W04')}'));

  // T8
  final fear = xmCompute(
      const XmInput(species: 'dog', weightKg: 15, ageMonths: 36, behavior: 'fear_water', fearTraumaHistory: true),
      p.xm);
  final txt = jsonEncode(fear.payload.toJson());
  out.add(CheckItem('T8', '相牧 G09 恐惧史：禁洪水法、只脱敏',
      fear.hitGates.contains('G09') && txt.contains('洪水法') && txt.contains('禁止') && txt.contains('脱敏'),
      'G09=${fear.hitGates.contains('G09')}'));

  // B3-dosage：公众卡全量矩阵不得出现剂量文本（对乙酰氨基酚/美洛昔康等）
  {
    final drugs = <String>[];
    for (final c in (p.pt['contraindications'] as List).cast<Map>()) {
      drugs.add(c['drug'] as String);
    }
    for (final k in (p.pt['cat_strict_limits'] as Map).keys) {
      drugs.add(k.toString());
    }
    var leaks = 0;
    for (final d in drugs) {
      for (final sp in ['dog', 'cat']) {
        final pc = ptCompute(PtInput(species: sp, weightKg: sp == 'cat' ? 4 : 20, drugName: d), p.pt);
        if (hasDoseText(jsonEncode(pc.toJson()))) leaks++;
      }
    }
    out.add(CheckItem('B3-D', '药疗公众卡：全量禁忌/严格限制组合均无剂量文本',
        leaks == 0, 'leaks=$leaks / ${drugs.length * 2}'));
  }

  // B3
  out.add(CheckItem('B3', 'sha256 已知向量 + 哈希确定性',
      sha256Hex('abc') == 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      sha256Hex('abc').substring(0, 12)));
  return out;
}

class CheckPage extends StatelessWidget {
  final ParamsBundle params;
  const CheckPage({super.key, required this.params});

  @override
  Widget build(BuildContext context) {
    final items = runAllChecks(params);
    final pass = items.where((e) => e.pass).length;
    return Scaffold(
      appBar: AppBar(title: const Text('自检 · T1–T8')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (pass == items.length ? Colors.green : Colors.red).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text('$pass / ${items.length} 通过${pass == items.length ? ' ✓ 这个文件可信' : ' ✗ 存在问题'}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 8),
          Text('参数包 sha256 ${params.sha256Hexes}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
          const SizedBox(height: 12),
          ...items.map((e) => ListTile(
                dense: true,
                leading: Icon(e.pass ? Icons.check_circle : Icons.error, color: e.pass ? Colors.green : Colors.red),
                title: Text('${e.id}  ${e.title}', style: const TextStyle(fontSize: 13)),
                subtitle: Text(e.detail, style: const TextStyle(fontSize: 11)),
              )),
        ],
      ),
    );
  }
}
