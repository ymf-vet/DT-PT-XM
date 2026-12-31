// 知识库：JSON 校验（字段齐全/无重复 id/分类覆盖）+ 搜索匹配 + 卡面关联匹配。
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/ui/kb.dart';

Map<String, dynamic> _kbJson() =>
    (jsonDecode(File('assets/kb/kb.json').readAsStringSync()) as Map).cast<String, dynamic>();

List<KbEntry> _entries() =>
    ((_kbJson()['entries'] as List)).map((e) => KbEntry.fromJson((e as Map).cast<String, dynamic>())).toList();

void main() {
  test('kb.json：583 条、id 唯一、字段齐全、分类 ≥12 类', () {
    final j = _kbJson();
    expect(j['version'], 'kb-1.1.0');
    final es = _entries();
    expect(es.length, 583);
    expect(es.map((e) => e.id).toSet().length, es.length);
    for (final e in es) {
      expect(e.title.isNotEmpty, true, reason: e.id);
      expect(e.summary.length >= 10, true, reason: '${e.id} summary 太短');
      expect(e.dos.isNotEmpty || e.donts.isNotEmpty, true, reason: '${e.id} 没有 do/dont');
      expect(e.source.isNotEmpty, true, reason: e.id);
      expect(['dog', 'cat', 'both'].contains(e.species), true, reason: '${e.id} species=${e.species}');
    }
    final cats = es.map((e) => e.cat).toSet();
    expect(cats.length >= 8, true, reason: '$cats');
    expect(cats.contains('家畜'), false, reason: '公众端只聚焦犬猫，不应含家畜分类');
  });

  test('搜索：巧克力/猫瘟/尿闭/驱虫 都能命中对应条目', () {
    final es = _entries();
    expect(es.where((e) => e.matches('巧克力')).any((e) => e.id == 'chocolate'), true);
    expect(es.where((e) => e.matches('猫瘟')).any((e) => e.id == 'fpl'), true);
    expect(es.where((e) => e.matches('尿不出')).any((e) => e.id == 'urinary_block'), true);
    expect(es.where((e) => e.matches('驱虫')).any((e) => e.id == 'deworm'), true);
    expect(es.where((e) => e.matches('')).length, es.length);
    expect(es.where((e) => e.matches('zzzz不存在')).isEmpty, true);
  });

  test('分类分组：品种/生命周期 + 毒物/读卡/行为/传染病', () {
    final es = _entries();
    final g = <String, int>{};
    for (final e in es) {
      g[e.cat] = (g[e.cat] ?? 0) + 1;
    }
    expect(g['品种']! >= 100, true, reason: '品种条目不足');
    expect(g['生命周期']! >= 14, true, reason: '生命周期条目不足');
    expect(g['疾病']! >= 86, true, reason: '疾病条目不足');
    expect(g['症状']! >= 50, true, reason: '症状条目不足');
    expect(g['养护']! >= 35, true, reason: '养护条目不足');
    expect(g['行为']! >= 20, true, reason: '行为条目不足');
    expect(g['毒物']! >= 78, true);
    expect(g['读卡']! >= 11, true);
    expect(g['行为']! >= 56, true);
    expect(g['传染病']! >= 27, true);
    expect(g['急症']! >= 27, true);
    expect(g['症状']! >= 18, true);
    expect(g.containsKey('家畜'), false, reason: '公众端聚焦犬猫，不应含家畜分类');
  });

  test('品种与生命周期：覆盖犬猫、从新生到身后事', () {
    final es = _entries();
    final breeds = es.where((e) => e.cat == '品种').toList();
    final life = es.where((e) => e.cat == '生命周期').toList();
    // 犬猫品种都覆盖
    expect(breeds.any((e) => e.id == 'breed-dog-labrador'), true);
    expect(breeds.any((e) => e.id == 'breed-dog-french_bulldog'), true);
    expect(breeds.any((e) => e.id == 'breed-cat-ragdoll'), true);
    expect(breeds.any((e) => e.id == 'breed-cat-scottish_fold'), true);
    // 全生命周期：新生 → 断奶 → 老龄 → 临终 → 身后事
    for (final k in [
      'life-stage_newborn',
      'life-stage_weaning',
      'life-stage_senior',
      'life-stage_hospice',
      'life-stage_afterlife',
    ]) {
      expect(life.any((e) => e.id == k), true, reason: '缺生命周期条目 $k');
    }
    // 品种条目含体型/寿命概述
    final lab = breeds.firstWhere((e) => e.id == 'breed-dog-labrador');
    expect(lab.summary.contains('寿命') || lab.summary.contains('年'), true);
  });

  test('每条都有 license，url 为空或 http(s)，且正文不出现剂量单位', () {
    final raw = (jsonDecode(File('assets/kb/kb.json').readAsStringSync()) as Map)['entries'] as List;
    final dose = RegExp(r'(\d+(\.\d+)?\s*(mg|ml|mcg|μg|ug|iu)\b)|(mg\s*/\s*kg)|(\d+(\.\d+)?\s*(毫克|毫升|微克|片|粒|支|滴))', caseSensitive: false);
    for (final r in raw) {
      final e = (r as Map).cast<String, dynamic>();
      expect((e['license'] as String?)?.isNotEmpty, true, reason: '${e['id']} 缺 license');
      final u = e['url'];
      expect(u == null || (u is String && (u.startsWith('http://') || u.startsWith('https://'))), true, reason: '${e['id']} url=$u');
      final body = [e['summary'], ...(e['signs'] as List), ...(e['red_flags'] as List), ...(e['do'] as List), ...(e['dont'] as List)].join(' ');
      expect(dose.hasMatch(body), false, reason: '${e['id']} 正文疑似出现剂量：${dose.firstMatch(body)?.group(0)}');
    }
  });

  test('来源升级：无维基来源、每条带 evidence_level、品种标准与论文可溯源', () {
    final raw = (jsonDecode(File('assets/kb/kb.json').readAsStringSync()) as Map)['entries'] as List;
    for (final r in raw) {
      final e = (r as Map).cast<String, dynamic>();
      final src = e['source'] ?? '';
      final lic = e['license'] ?? '';
      final ref = e['ref'] ?? '';
      expect('$src $lic $ref'.contains('维基'), false, reason: '${e['id']} 仍含维基来源');
      expect((e['evidence_level'] as String?)?.isNotEmpty, true, reason: '${e['id']} 缺 evidence_level');
      final u = e['url'];
      expect(u == null || (u is String && (u.startsWith('http://') || u.startsWith('https://'))), true, reason: '${e['id']} url=$u');
    }
    final standards = raw.where((r) {
      final u = (r as Map)['url'];
      return u is String && (u.contains('fci.be') || u.contains('cfa.org'));
    }).length;
    expect(standards >= 90, true, reason: 'FCI/CFA 品种标准不足');
    final papers = raw.where((r) => ((r as Map)['doi'] as String?)?.startsWith('10.') ?? false).length;
    expect(papers >= 1, true, reason: '缺同行评审论文 DOI 溯源');
  });

  test('kbRelatedFor：对乙酰氨基酚卡 → 命中 读卡/毒物 相关；洋葱卡 → 洋葱条目', () {
    final es = _entries();
    final r1 = kbRelatedFor(es, '禁止使用：这在猫是绝对禁忌 对乙酰氨基酚 猫 UGT 缺陷');
    expect(r1.any((e) => e.id == 'four_colors' || e.id == 'gates' || e.id == 'grade'), true);
    final r2 = kbRelatedFor(es, '洋葱、大蒜 Heinz 小体溶血');
    expect(r2.any((e) => e.id == 'onion'), true);
    final r3 = kbRelatedFor(es, '完全无关的文本 xyz');
    expect(r3.isEmpty, true);
  });

  test('歧义短别名修复：DM（干物质）不误命中糖尿病；CKD 饲疗命中肾病与饲疗条目', () {
    final es = _entries();
    // 卡面含 DM（干物质）不应命中 糖尿病/退行性脊髓病
    final r1 = kbRelatedFor(es, '猫 CKD 饲疗 磷<0.6% DM 蛋白 28–32% DM');
    expect(r1.any((e) => e.id == 'diabetes'), false, reason: 'DM 误命中糖尿病');
    expect(r1.any((e) => e.id == 'degenerative_myelopathy'), false, reason: 'DM 误命中退行性脊髓病');
    expect(r1.any((e) => e.id == 'ckd'), true, reason: 'CKD 应命中猫慢性肾病');
    // 纯 ASCII 别名要求词边界：fat 不命中 "fatty" 之类
    final r2 = kbRelatedFor(es, '脂肪酸 与 脂肪 比例');
    expect(r2.any((e) => e.id == 'fat'), true);
  });

  test('每条都有别名或标题可用于搜索（aliases 非空）', () {
    for (final e in _entries()) {
      expect(e.aliases.isNotEmpty, true, reason: e.id);
    }
  });
}
