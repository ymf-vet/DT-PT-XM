// 三册内核的补充测试（原文口径与边界）
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/dose_guard.dart';
import 'package:yushi/core/dt.dart';
import 'package:yushi/core/models.dart';
import 'package:yushi/core/pt.dart';
import 'package:yushi/core/xm.dart';

Map<String, dynamic> load(String n) =>
    (jsonDecode(File('../params/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  final dtP = load('dt');
  final ptP = load('pt');
  final xmP = load('xm');

  group('DT 饲疗', () {
    test('猫：含 H04 牛磺酸/碳水硬约束；C 级置信标注', () {
      final r = dtCompute(const DtInput(species: 'cat', weightKg: 4.0), dtP);
      final text = jsonEncode(r.payload.toJson());
      expect(text.contains('牛磺酸'), true);
      expect(text.contains('碳水'), true);
      expect(r.payload.basis.any((b) => b.grade == Grade.c), true);
      expect(r.payload.basis.any((b) => b.grade == Grade.b), true);
    });

    test('大型犬：出 GDV 风险控制（单次<35%、饭后>60min）', () {
      final r = dtCompute(const DtInput(species: 'dog', weightKg: 35.0), dtP);
      final text = jsonEncode(r.payload.toJson());
      expect(text.contains('GDV'), true);
      expect(text.contains('35%'), true);
      expect(text.contains('60'), true);
    });

    test('换粮过渡：犬 7–10d 10%/日、猫 7–14d 8%/日（中点 9/11 天）', () {
      final dog = dtCompute(const DtInput(species: 'dog', weightKg: 12.0), dtP);
      final cat = dtCompute(const DtInput(species: 'cat', weightKg: 4.0), dtP);
      expect(dog.transitionDays, 9);
      expect(dog.transitionVPctPerDay, 10);
      expect(cat.transitionDays, 11);
      expect(cat.transitionVPctPerDay, 8);
    });

    test('猫结石史：黄卡，优先兽医处方粮', () {
      final r = dtCompute(const DtInput(species: 'cat', weightKg: 4.0, concern: 'stone'), dtP);
      expect(r.payload.level, VerdictLevel.yellow);
      expect(r.payload.headline.contains('结石'), true);
    });

    test('季节修正：夏 I_CH −0.2 / 冬 +0.3；幼年与老年阶段系数进卡面', () {
      final summer = dtCompute(const DtInput(species: 'dog', weightKg: 12, season: 'summer'), dtP);
      final sTxt = jsonEncode(summer.payload.toJson());
      expect(sTxt.contains('夏养心脾'), true);
      expect(sTxt.contains('I_CH −0.2'), true);
      final winter = dtCompute(const DtInput(species: 'dog', weightKg: 12, season: 'winter'), dtP);
      expect(jsonEncode(winter.payload.toJson()).contains('冬养肾'), true);
      final juv = dtCompute(const DtInput(species: 'dog', weightKg: 5, ageStage: 'juvenile'), dtP);
      expect(jsonEncode(juv.payload.toJson()).contains('×1.3–2.0'), true);
      final senior = dtCompute(const DtInput(species: 'dog', weightKg: 12, ageStage: 'senior'), dtP);
      final srTxt = jsonEncode(senior.payload.toJson());
      expect(srTxt.contains('I_CH 偏温'), true);
      expect(srTxt.contains('G7'), true);
    });

    test('猫 CKD：黄卡，给饮水 60/80 ml/kg·日、磷与 G10 向量', () {
      final r = dtCompute(const DtInput(species: 'cat', weightKg: 4.0, concern: 'kidney'), dtP);
      expect(r.payload.level, VerdictLevel.yellow);
      final t = jsonEncode(r.payload.toJson());
      expect(t.contains('ml/kg·日'), true);
      expect(t.contains('磷<0.6%'), true);
      expect(t.contains('G10'), true);
      expect(t.contains('尿团'), true);
    });

    test('新关切：皮肤/关节/应激 → 黄卡且各有专项动作；妊娠/泌乳有专项', () {
      for (final c in ['skin', 'joint', 'stress', 'urinary']) {
        final r = dtCompute(DtInput(species: 'cat', weightKg: 4.0, concern: c), dtP);
        expect(r.payload.level, VerdictLevel.yellow, reason: c);
      }
      final p = dtCompute(const DtInput(species: 'cat', weightKg: 4.0, pregnant: true), dtP);
      expect(jsonEncode(p.payload.toJson()).contains('妊娠期'), true);
      final l = dtCompute(const DtInput(species: 'dog', weightKg: 10, lactating: true), dtP);
      expect(jsonEncode(l.payload.toJson()).contains('泌乳期'), true);
    });

    test('五味目标向量与推荐食材：犬日常 G6、猫日常 G8', () {
      final dog = dtCompute(const DtInput(species: 'dog', weightKg: 12), dtP);
      final dTxt = jsonEncode(dog.payload.toJson());
      expect(dTxt.contains('五味目标（G6'), true);
      expect(dTxt.contains('推荐食材'), true);
      final cat = dtCompute(const DtInput(species: 'cat', weightKg: 4), dtP);
      expect(jsonEncode(cat.payload.toJson()).contains('五味目标（G8'), true);
    });
  });

  group('PT 药疗', () {
    test('G0：体重超登记范围 → 灰卡（不可信不显示）', () {
      final r = ptCompute(const PtInput(species: 'dog', weightKg: 200, drugName: '阿莫西林'), ptP);
      expect(r.gates['G0'], 'fail');
      expect(r.level, VerdictLevel.gray);
    });

    test('未命中禁忌表：绿卡，但声明"只是表内未收录，不等于安全"', () {
      final r = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '阿莫西林'), ptP);
      expect(r.level, VerdictLevel.green);
      expect(jsonEncode(r.toJson()).contains('不等于安全'), true);
    });

    test('猫 + 美洛昔康：严格限制 → 黄卡；合并慢性肾病时加红线', () {
      final r = ptCompute(
          const PtInput(species: 'cat', weightKg: 4, drugName: '美洛昔康', kidneyDisease: true), ptP);
      expect(r.level, VerdictLevel.yellow);
      expect(r.gates['G2'], 'warn');
      expect(r.redlines.any((e) => e.contains('慢性肾病')), true);
    });

    test('犬 + MDR1 缺陷 + 伊维菌素 → 黄卡（F02/F07）；无缺陷 → 绿卡', () {
      final w = ptCompute(
          const PtInput(species: 'dog', weightKg: 20, drugName: '伊维菌素', mdr1Defect: true), ptP);
      expect(w.level, VerdictLevel.yellow);
      final ok = ptCompute(const PtInput(species: 'dog', weightKg: 20, drugName: '伊维菌素'), ptP);
      expect(ok.level, VerdictLevel.green);
    });

    test('误食场景红卡：给"立刻就医"动作与红线', () {
      final r = ptCompute(
          const PtInput(species: 'cat', weightKg: 4, drugName: '阿莫西林', situation: 'ingestion'), ptP);
      expect(r.level != VerdictLevel.red, true);
      final r2 = ptCompute(
          const PtInput(species: 'cat', weightKg: 4, drugName: '对乙酰氨基酚', situation: 'ingestion'), ptP);
      expect(r2.level, VerdictLevel.red);
      expect(r2.redlines.any((e) => e.contains('误食') || e.contains('医院')), true);
      // 百合对猫剧毒（知识库扩量后入表）→ 红卡
      final lily = ptCompute(
          const PtInput(species: 'cat', weightKg: 4, drugName: '百合', situation: 'ingestion'), ptP);
      expect(lily.level, VerdictLevel.red);
    });

    test('妊娠条件：四环素/恩诺沙星在妊娠动物 → 红卡；非妊娠成年犬恩诺沙星 → 绿卡', () {
      final tetra = ptCompute(
          const PtInput(species: 'dog', weightKg: 10, drugName: '四环素', pregnant: true), ptP);
      expect(tetra.level, VerdictLevel.red);
      final enroPreg = ptCompute(
          const PtInput(species: 'dog', weightKg: 10, drugName: '恩诺沙星', ageMonths: 24, pregnant: true), ptP);
      expect(enroPreg.level, VerdictLevel.red);
      expect(enroPreg.gates['G2'], 'fail');
      final enroOk = ptCompute(
          const PtInput(species: 'dog', weightKg: 10, drugName: '恩诺沙星', ageMonths: 24), ptP);
      expect(enroOk.level, VerdictLevel.green);
    });

    test('年龄阶段与器官状态：<4 月龄 / >9 岁 / 肝病进卡面；全卡无剂量', () {
      final infant = ptCompute(
          const PtInput(species: 'dog', weightKg: 3, drugName: '阿莫西林', ageMonths: 2), ptP);
      expect(jsonEncode(infant.toJson()).contains('幼龄（<4 月）'), true);
      final senior = ptCompute(
          const PtInput(species: 'cat', weightKg: 4, drugName: '阿莫西林', ageMonths: 120), ptP);
      expect(jsonEncode(senior.toJson()).contains('老龄（>9 岁）'), true);
      final liver = ptCompute(
          const PtInput(species: 'dog', weightKg: 10, drugName: '阿莫西林', liverDisease: true), ptP);
      expect(jsonEncode(liver.toJson()).contains('肝病'), true);
      for (final c in [infant, senior, liver]) {
        expect(hasDoseText(jsonEncode(c.toJson())), false);
      }
    });

    test('误食 + 木糖醇（犬）：红卡 + 急救步骤 + 条目 first_aid 动作，无剂量', () {
      final r = ptCompute(
          const PtInput(species: 'dog', weightKg: 8, drugName: '木糖醇', situation: 'ingestion'), ptP);
      expect(r.level, VerdictLevel.red);
      final t = jsonEncode(r.toJson());
      expect(t.contains('误食处理'), true);
      expect(t.contains('木糖醇'), true);
      expect(hasDoseText(t), false);
      final safe = ptCompute(
          const PtInput(species: 'dog', weightKg: 8, drugName: '阿莫西林', situation: 'ingestion'), ptP);
      expect(jsonEncode(safe.toJson()).contains('误食处理'), true);
    });

    test('B3 守门：多组药疗卡全卡无剂量文本', () {
      const cases = [
        PtInput(species: 'cat', weightKg: 4, drugName: '美洛昔康'),
        PtInput(species: 'cat', weightKg: 4, drugName: '地塞米松'),
        PtInput(species: 'cat', weightKg: 4, drugName: '细辛'),
        PtInput(species: 'cat', weightKg: 4, drugName: '甘草'),
        PtInput(species: 'dog', weightKg: 10, drugName: '对乙酰氨基酚'),
        PtInput(species: 'dog', weightKg: 10, drugName: '伊维菌素', mdr1Defect: true),
      ];
      for (final i in cases) {
        final c = ptCompute(i, ptP);
        expect(hasDoseText(jsonEncode(c.toJson())), false, reason: '${i.drugName} 出现剂量文本');
      }
    });

    test('G1 法规禁用：公众端不存清单实体 → n/a（如实标注）', () {
      final r = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '阿莫西林'), ptP);
      expect(r.gates['G1'], 'n/a');
      expect(r.gates['G3'], 'n/a');
    });
  });

  group('XM 相牧', () {
    test('犬 6 月龄 → G01 幼龄：黄卡 + 限置', () {
      final r = xmCompute(const XmInput(species: 'dog', weightKg: 10, ageMonths: 6), xmP);
      expect(r.hitGates.contains('G01'), true);
      expect(r.payload.level, VerdictLevel.yellow);
    });

    test('犬 40kg 12 月龄大型犬 → G01 仍未解除（保守 18 月）；20 月龄解除', () {
      final young = xmCompute(const XmInput(species: 'dog', weightKg: 40, ageMonths: 12), xmP);
      expect(young.hitGates.contains('G01'), true);
      final grown = xmCompute(const XmInput(species: 'dog', weightKg: 40, ageMonths: 20), xmP);
      expect(grown.hitGates.contains('G01'), false);
    });

    test('猫 4 kg：l_phys=20×1=20，l_att=6×0.8=4.8 → 4.8 min（注意受限）', () {
      final r = xmCompute(const XmInput(species: 'cat', weightKg: 4, ageMonths: 24), xmP);
      expect(r.lPhys, closeTo(20, 1e-9));
      expect(r.lAtt, closeTo(4.8, 1e-9));
      expect(r.sessionMinutes, closeTo(4.8, 1e-9));
    });

    test('心肺疾病 G06 → 红卡，禁训', () {
      final r = xmCompute(
          const XmInput(species: 'dog', weightKg: 20, ageMonths: 24, heartLungDisease: true), xmP);
      expect(r.hitGates.contains('G06'), true);
      expect(r.payload.level, VerdictLevel.red);
    });

    test('用户打算练 30 分钟 > 上限 → 截断并提示（V07）', () {
      final r = xmCompute(
          const XmInput(species: 'dog', weightKg: 20, ageMonths: 24, sessionMinutesInput: 30), xmP);
      expect(r.sessionMinutes, closeTo(13.8, 1e-9));
      expect(jsonEncode(r.payload.toJson()).contains('截断'), true);
    });

    test('短头品种 G04：命中并给时段门控', () {
      final r = xmCompute(
          const XmInput(species: 'dog', weightKg: 12, ageMonths: 30, brachycephalic: true), xmP);
      expect(r.hitGates.contains('G04'), true);
      expect(r.payload.level, VerdictLevel.yellow);
    });

    test('老龄 >9 岁：L_att × 0.8 → 11.04 min；依据注明老龄下调', () {
      final r = xmCompute(const XmInput(species: 'dog', weightKg: 20, ageMonths: 120), xmP);
      expect(r.lAtt, closeTo(11.04, 1e-9));
      expect(r.sessionMinutes, closeTo(11.04, 1e-9));
      expect(jsonEncode(r.payload.toJson()).contains('老龄'), true);
    });

    test('G03 泌乳 / G11 新到家 → 黄卡；G14 药物影响期 → 红卡', () {
      final lac = xmCompute(
          const XmInput(species: 'dog', weightKg: 20, ageMonths: 36, lactating: true), xmP);
      expect(lac.hitGates.contains('G03'), true);
      expect(lac.payload.level, VerdictLevel.yellow);
      final wild = xmCompute(
          const XmInput(species: 'cat', weightKg: 4, ageMonths: 24, wildOrNew: true), xmP);
      expect(wild.hitGates.contains('G11'), true);
      expect(wild.payload.level, VerdictLevel.yellow);
      final med = xmCompute(
          const XmInput(species: 'dog', weightKg: 20, ageMonths: 36, onMedication: true), xmP);
      expect(med.hitGates.contains('G14'), true);
      expect(med.payload.level, VerdictLevel.red);
    });

    test('季节负荷倍率：夏 0.8 → 11.04；秋 1.1 → 15.18；不分季节 13.8', () {
      final summer = xmCompute(
          const XmInput(species: 'dog', weightKg: 20, ageMonths: 24, season: 'summer'), xmP);
      expect(summer.sessionMinutes, closeTo(11.04, 1e-9));
      final autumn = xmCompute(
          const XmInput(species: 'dog', weightKg: 20, ageMonths: 24, season: 'autumn'), xmP);
      expect(autumn.sessionMinutes, closeTo(15.18, 1e-9));
      final none = xmCompute(const XmInput(species: 'dog', weightKg: 20, ageMonths: 24), xmP);
      expect(none.sessionMinutes, closeTo(13.8, 1e-9));
    });

    test('行为方案：咬手给步骤 + 禁止项 + 负荷规则 + 中止闸 W01–W09', () {
      final r = xmCompute(
          const XmInput(species: 'dog', weightKg: 12, ageMonths: 30, behavior: 'bite'), xmP);
      final t = jsonEncode(r.payload.toJson());
      expect(t.contains('方案：'), true);
      expect(t.contains('禁止：'), true);
      expect(t.contains('W01'), true);
      expect(t.contains('休整'), true);
      expect(t.contains('周递增'), true);
      expect(t.contains('厌恶刺激默认 0'), true);
    });

    test('学习敏感期：犬 2 月龄提示社会化；猫 1 月龄提示抚摸耐受', () {
      final dog = xmCompute(const XmInput(species: 'dog', weightKg: 4, ageMonths: 2), xmP);
      expect(jsonEncode(dog.payload.toJson()).contains('学习敏感期'), true);
      expect(jsonEncode(dog.payload.toJson()).contains('社会化'), true);
      final cat = xmCompute(const XmInput(species: 'cat', weightKg: 1.2, ageMonths: 1), xmP);
      expect(jsonEncode(cat.payload.toJson()).contains('抚摸耐受'), true);
    });

    test('用途权重：sport 进依据（Z 0.35）', () {
      final r = xmCompute(
          const XmInput(species: 'dog', weightKg: 20, ageMonths: 24, purpose: 'sport'), xmP);
      final t = jsonEncode(r.payload.toJson());
      expect(t.contains('用途权重（竞技/展示）'), true);
      expect(t.contains('Z 0.35'), true);
    });

    test('物种未收录 → G0 灰卡', () {
      final r = xmCompute(const XmInput(species: 'horse', weightKg: 400, ageMonths: 60), xmP);
      expect(r.payload.level, VerdictLevel.gray);
      expect(r.payload.gates['G0'], 'fail');
    });
  });
}
