// 自检页同源断言：runAllChecks 必须全绿；显示策略 B3 断言。
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/models.dart';
import 'package:yushi/main.dart' show ParamsBundle;
import 'package:yushi/ui/check.dart';
import 'package:yushi/ui/policy.dart';

void main() {
  final dt = (jsonDecode(File('../params/dt.json').readAsStringSync()) as Map).cast<String, dynamic>();
  final pt = (jsonDecode(File('../params/pt.json').readAsStringSync()) as Map).cast<String, dynamic>();
  final xm = (jsonDecode(File('../params/xm.json').readAsStringSync()) as Map).cast<String, dynamic>();
  final params = ParamsBundle(dt, pt, xm, 'test-sha');

  test('#check 自检页 T1–T8 全绿', () {
    final items = runAllChecks(params);
    final failed = items.where((e) => !e.pass).map((e) => '${e.id}:${e.detail}').toList();
    expect(failed, isEmpty, reason: failed.join(' | '));
    expect(items.length, 10);
  });

  test('B3 显示策略：C 级不给单点、D 级不出数字、剂量永不显示', () {
    expect(canShowNumber(Grade.b), true);
    expect(canShowNumber(Grade.c), false);
    expect(canShowNumber(Grade.d), false);
    expect(canShowNumber(Grade.b, isDose: true), false);
    expect(cGradeDisplay(Grade.c, single: '13.8'), isNot(contains('13.8')));
    expect(cGradeDisplay(Grade.d, single: '123'), contains('不出数字'));
    expect(cGradeDisplay(Grade.b, isDose: true), contains('不出剂量'));
  });

  test('B3 剂量文本断言：命中即视为 bug', () {
    expect(cardHasDoseText('建议每次 10 mg/kg'), true);
    expect(cardHasDoseText('每日 200 毫克'), true);
    expect(cardHasDoseText('体检 3 分钟入睡时长 13.8 分钟'), false);
  });
}
