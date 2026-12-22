// 无依赖 golden runner：直接用 dart 运行，验证 core 纯函数。
// 用法：dart run test/run_golden.dart
import 'dart:convert';
import 'dart:io';

import '../lib/core/dt.dart';
import '../lib/core/hash.dart';
import '../lib/core/models.dart';
import '../lib/core/pt.dart';
import '../lib/core/xm.dart';

int failed = 0;
int passed = 0;

void check(String name, bool cond, [String? detail]) {
  if (cond) {
    passed++;
    print('  PASS  $name');
  } else {
    failed++;
    print('  FAIL  $name ${detail ?? ''}');
  }
}

bool near(num a, num b, [num eps = 1e-3]) => (a - b).abs() <= eps;

Map<String, dynamic> load(String name) =>
    (jsonDecode(File('../params/$name.json').readAsStringSync()) as Map)
        .cast<String, dynamic>();

void main() {
  final dtP = load('dt');
  final ptP = load('pt');
  final xmP = load('xm');

  print('T1 贝叶斯');
  final b = bayesUpdate(60, 8, 6, 72, 6);
  check('mu_post≈70.97', near(b[0], 70.97, 0.011), '${b[0]}');
  check('sig_post≈2.34', near(b[1], 2.34, 0.011), '${b[1]}');

  print('T2 ich / v_diet / flavor_check');
  final items = <List<dynamic>>[
    [100.0, 1.0, 0.3, [0.0, 0.0, 1.0, 0.0, 0.0], 'chicken'],
    [50.0, 0.8, -0.2, [0.0, 0.2, 0.6, 0.1, 0.1], 'fish'],
    [10.0, 1.0, 0.0, null, 'probiotic'],
  ];
  check('I_CH=22/150', near(ich(items), 22 / 150, 1e-9), '${ich(items)}');
  final v = vDiet(items)!;
  check('V_diet[1]', near(v[1], (50 * 0.8 * 0.2) / 140, 1e-9));
  check('sum(V_diet)=1', near(v.reduce((a, b) => a + b), 1.0, 2e-3));
  const grp = [0.05, 0.05, 0.60, 0.10, 0.20];
  check('flavor PASS', flavorCheck([0.05, 0.05, 0.62, 0.10, 0.18], grp) == 'PASS');
  check('flavor FAIL', flavorCheck([0.05, 0.05, 0.67, 0.10, 0.13], grp).startsWith('FAIL'));
  check('flavor deferred', flavorCheck(null, grp) == 'deferred');

  print('T3 折算系数');
  check('dog20 rho≈0.1163', near(rhoFormula(20, 1.3, 1.0), 0.1163, 0.001), '${rhoFormula(20, 1.3, 1.0)}');
  check('cat4 rho≈0.0281', near(rhoFormula(4, 1.5, 0.7), 0.0281, 0.001), '${rhoFormula(4, 1.5, 0.7)}');

  print('T4 猫 + 对乙酰氨基酚');
  final p = ptCompute(
    const PtInput(species: 'cat', weightKg: 4, drugName: '对乙酰氨基酚'),
    ptP,
  );
  check('G2=fail', p.gates['G2'] == 'fail');
  check('red', p.level == VerdictLevel.red);
  check('headline 禁止', p.headline.contains('禁止'));
  final ptext = jsonEncode(p.toJson());
  check('无 mg 文本', !RegExp(r'\bmg\b').hasMatch(ptext));
  final dogGrape = ptCompute(const PtInput(species: 'dog', weightKg: 10, drugName: '葡萄'), ptP);
  check('犬葡萄 red', dogGrape.level == VerdictLevel.red);
  final dogOnion = ptCompute(const PtInput(species: 'dog', weightKg: 8, drugName: '洋葱'), ptP);
  check('犬洋葱 red', dogOnion.level == VerdictLevel.red);
  final young = ptCompute(
      const PtInput(species: 'dog', weightKg: 8, drugName: '恩诺沙星', ageMonths: 5), ptP);
  check('幼犬恩诺沙星 yellow', young.level == VerdictLevel.yellow, verdictName(young.level));
  final adult = ptCompute(
      const PtInput(species: 'dog', weightKg: 8, drugName: '恩诺沙星', ageMonths: 24), ptP);
  check('成犬恩诺沙星 green', adult.level == VerdictLevel.green, verdictName(adult.level));

  print('T5 kappa');
  check('cat kappa_safe 0.28', (ptP['kappa_safe'] as Map)['cat_UGT'] == 0.28);
  check('cat kappa_path 0.10', (ptP['kappa_safe'] as Map)['cat_UGT_path'] == 0.10);

  print('T6 课时长');
  final raw = sessionMinutesRaw(lPhysRef: 30, lAttRef: 12, wRef: 20, lMax: 4, wKg: 20);
  check('L_phys=30', near(raw[0], 30.0));
  check('L_att=13.8', near(raw[1], 13.8));
  check('cap=13.8', near(raw[2], 13.8));
  var threw = false;
  try {
    sessionMinutesRaw(lPhysRef: 30, lAttRef: 12, wRef: 20, lMax: 4, wKg: 20, wrongAnchorKg: 500);
  } catch (_) {
    threw = true;
  }
  check('误用马锚必报错', threw);

  print('T7 热应激');
  final hot = xmCompute(
      const XmInput(species: 'dog', weightKg: 20, ageMonths: 24, todayTempC: 30), xmP);
  check('W04 hit', hot.hitGates.contains('W04'));
  check('yellow', hot.payload.level == VerdictLevel.yellow);
  var thiErr = false;
  try {
    heatStressHit(species: 'dog', heatMetric: 'THI', value: 78, params: xmP);
  } catch (_) {
    thiErr = true;
  }
  check('THI 量纲错配必报错', thiErr);
  final normal = xmCompute(const XmInput(species: 'dog', weightKg: 20, ageMonths: 24), xmP);
  check('normal 13.8', near(normal.sessionMinutes, 13.8));
  check('normal green', normal.payload.level == VerdictLevel.green, verdictName(normal.payload.level));

  print('T8 G09 恐惧');
  final fear = xmCompute(
      const XmInput(
          species: 'dog', weightKg: 15, ageMonths: 36, behavior: 'fear_water', fearTraumaHistory: true),
      xmP);
  check('G09 hit', fear.hitGates.contains('G09'));
  final ftext = jsonEncode(fear.payload.toJson());
  check('禁洪水法', ftext.contains('洪水法') && ftext.contains('禁止'));
  check('脱敏', ftext.contains('脱敏'));

  print('杂项');
  check('sha256 abc', sha256Hex('abc') ==
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  const inp = DtInput(species: 'cat', weightKg: 4.0);
  final a1 = dtCompute(inp, dtP, ts: 1000);
  final a2 = dtCompute(inp, dtP, ts: 1000);
  check('确定性哈希', a1.payload.payloadHash == a2.payload.payloadHash);
  check('DT 猫 yellow/green', a1.payload.level == VerdictLevel.green, verdictName(a1.payload.level));

  print('\n== $passed passed, $failed failed ==');
  if (failed > 0) exit(1);
}
