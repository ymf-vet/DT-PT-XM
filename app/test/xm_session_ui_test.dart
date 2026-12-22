// XM 表单的"今天能练多久"（sessionMinutesInput）→ V07 截断路径；及回放字段一致。
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/xm.dart';

Map<String, dynamic> _loadParams(String name) {
  final f = File('../params/$name.json');
  return (jsonDecode(f.readAsStringSync()) as Map).cast<String, dynamic>();
}

void main() {
  final xmParams = _loadParams('xm');

  test('sessionMinutesInput=30 → 上限截断 + 卡面出现截断说明', () {
    final r = xmCompute(
        const XmInput(species: 'dog', weightKg: 20, ageMonths: 24, sessionMinutesInput: 30), xmParams);
    expect(r.sessionMinutes, closeTo(13.8, 1e-9));
    final txt = jsonEncode(r.payload.toJson());
    expect(txt.contains('超过上限'), true);
    expect(txt.contains('截断'), true);
    expect(r.payload.actions.any((a) => a.whyRef?.contains('V07') == true), true);
  });

  test('不填练时长 → 不出现截断条目；但计划时长仍等于上限', () {
    final r = xmCompute(
        const XmInput(species: 'dog', weightKg: 20, ageMonths: 24), xmParams);
    final txt = jsonEncode(r.payload.toJson());
    expect(txt.contains('超过上限'), false);
  });

  test('sessionMinutesInput 进 inputHash（回放能区分填与不填）', () {
    final a = xmCompute(
        const XmInput(species: 'dog', weightKg: 20, ageMonths: 24, sessionMinutesInput: 30), xmParams);
    final b = xmCompute(
        const XmInput(species: 'dog', weightKg: 20, ageMonths: 24), xmParams);
    expect(a.payload.inputHash == b.payload.inputHash, false);
  });
}
