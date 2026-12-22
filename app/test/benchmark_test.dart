// §12.2 性能口径：单次内核计算 ≤ 5 ms（三册各自取 1000 次中位数，另跑一轮最坏路径）。
// 说明：用真实参数包 + 最常用输入；Dart VM（flutter test）下测，结果只作回归门槛，
// 不同机器绝对耗时会有差异，但 5 ms 的口径余量很大（实测远低于此）。
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/dt.dart';
import 'package:yushi/core/pt.dart';
import 'package:yushi/core/xm.dart';

Map<String, dynamic> _p(String n) =>
    (jsonDecode(File('../params/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

double _median(List<int> us) {
  us.sort();
  final n = us.length;
  return n.isOdd ? us[n ~/ 2].toDouble() : (us[n ~/ 2 - 1] + us[n ~/ 2]) / 2;
}

void main() {
  final dt = _p('dt');
  final pt = _p('pt');
  final xm = _p('xm');

  test('DT 内核：单次 ≤ 5 ms（中位数，1000 次）', () {
    const inp = DtInput(species: 'cat', weightKg: 4.2, concern: 'stool', currentFood: 'kibble');
    // 预热（JIT 编译）
    for (var i = 0; i < 50; i++) {
      dtCompute(inp, dt, ts: i);
    }
    final us = <int>[];
    for (var i = 0; i < 1000; i++) {
      final sw = Stopwatch()..start();
      dtCompute(inp, dt, ts: i);
      sw.stop();
      us.add(sw.elapsedMicroseconds);
    }
    final med = _median(us);
    // ignore: avoid_print
    print('DT 中位 ${med.toStringAsFixed(1)} µs（最大 ${us.last} µs）');
    expect(med, lessThan(5000));
  });

  test('PT 内核：单次 ≤ 5 ms（中位数，1000 次）', () {
    const inp = PtInput(species: 'cat', weightKg: 4.2, drugName: '美洛昔康', situation: 'want_to_ask');
    for (var i = 0; i < 50; i++) {
      ptCompute(inp, pt, ts: i);
    }
    final us = <int>[];
    for (var i = 0; i < 1000; i++) {
      final sw = Stopwatch()..start();
      ptCompute(inp, pt, ts: i);
      sw.stop();
      us.add(sw.elapsedMicroseconds);
    }
    final med = _median(us);
    // ignore: avoid_print
    print('PT 中位 ${med.toStringAsFixed(1)} µs（最大 ${us.last} µs）');
    expect(med, lessThan(5000));
  });

  test('XM 内核：单次 ≤ 5 ms（中位数，1000 次）', () {
    const inp = XmInput(species: 'dog', weightKg: 20, ageMonths: 24, behavior: 'jump');
    for (var i = 0; i < 50; i++) {
      xmCompute(inp, xm, ts: i);
    }
    final us = <int>[];
    for (var i = 0; i < 1000; i++) {
      final sw = Stopwatch()..start();
      xmCompute(inp, xm, ts: i);
      sw.stop();
      us.add(sw.elapsedMicroseconds);
    }
    final med = _median(us);
    // ignore: avoid_print
    print('XM 中位 ${med.toStringAsFixed(1)} µs（最大 ${us.last} µs）');
    expect(med, lessThan(5000));
  });

  test('最坏路径：PT 禁忌表全表扫描（对乙酰氨基酚/离子载体/甘草等）+ 妊娠 + 肾病 仍 ≤ 5 ms', () {
    final inputs = <PtInput>[
      const PtInput(species: 'cat', weightKg: 4, drugName: '对乙酰氨基酚', situation: 'ingestion', pregnant: true, kidneyDisease: true),
      const PtInput(species: 'dog', weightKg: 20, drugName: '莫能菌素', mdr1Defect: true),
      const PtInput(species: 'cat', weightKg: 4, drugName: '甘草', kidneyDisease: true),
      const PtInput(species: 'dog', weightKg: 15, drugName: '细辛', ageMonths: 5),
    ];
    for (var i = 0; i < 50; i++) {
      for (final inp in inputs) {
        ptCompute(inp, pt, ts: i);
      }
    }
    final us = <int>[];
    for (var i = 0; i < 500; i++) {
      for (final inp in inputs) {
        final sw = Stopwatch()..start();
        ptCompute(inp, pt, ts: i);
        sw.stop();
        us.add(sw.elapsedMicroseconds);
      }
    }
    final med = _median(us);
    // ignore: avoid_print
    print('PT 最坏路径中位 ${med.toStringAsFixed(1)} µs（最大 ${us.last} µs）');
    expect(med, lessThan(5000));
  });

  test('输出确定性：同输入同参数同 ts → payloadHash 一致（两次调用）', () {
    const dtIn = DtInput(species: 'dog', weightKg: 12, concern: 'weight');
    final a = dtCompute(dtIn, dt, ts: 123).payload.payloadHash;
    final b = dtCompute(dtIn, dt, ts: 123).payload.payloadHash;
    expect(a, b);

    const ptIn = PtInput(species: 'cat', weightKg: 4, drugName: '美洛昔康');
    expect(ptCompute(ptIn, pt, ts: 1).payloadHash, ptCompute(ptIn, pt, ts: 1).payloadHash);

    const xmIn = XmInput(species: 'cat', weightKg: 4, ageMonths: 12);
    expect(xmCompute(xmIn, xm, ts: 2).payload.payloadHash, xmCompute(xmIn, xm, ts: 2).payload.payloadHash);
  });
}
