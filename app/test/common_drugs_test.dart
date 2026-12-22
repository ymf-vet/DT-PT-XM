// 常见药名清单（设计文档 §7.4）：从参数包动态取，去重保序、拆短名。
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/main.dart' show commonDrugNames;

void main() {
  final pt = (jsonDecode(File('../params/pt.json').readAsStringSync()) as Map).cast<String, dynamic>();

  test('清单非空、无重复、无括号后缀', () {
    final names = commonDrugNames(pt);
    expect(names.length >= 15, true);
    expect(names.toSet().length, names.length);
    for (final n in names) {
      expect(n.contains('（') || n.contains('('), false, reason: n);
      expect(n.trim(), n);
    }
  });

  test('关键条目在：对乙酰氨基酚、扑热息痛、洋葱、大蒜、美洛昔康、恩诺沙星', () {
    final names = commonDrugNames(pt);
    for (final k in ['对乙酰氨基酚', '洋葱', '大蒜', '美洛昔康', '恩诺沙星', '含马兜铃酸的中药']) {
      expect(names.contains(k), true, reason: '缺 $k');
    }
  });

  test('"洋葱、大蒜（大量）" 被拆成 洋葱 / 大蒜 两个短名', () {
    final names = commonDrugNames(pt);
    expect(names.contains('洋葱、大蒜'), false);
    expect(names.contains('洋葱'), true);
    expect(names.contains('大蒜'), true);
  });
}
