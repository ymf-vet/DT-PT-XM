// 解释器：场景数据与几何基元测试。
// 纪律：每个场景至少有一种几何基元；每条说明卡必须有"为什么"(body) +
// "怎么如此"(how) + 来源(ref，原文节号或知识库/兽医常识)。
// 核心 14 场景（三册原文）额外保持"点/线/面"三基元齐备。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/ui/geo_explain.dart';

void main() {
  const coreKeys = [
    'acetaminophen', 'allometry', 'heat', 'taurine', 'switch', 'onion', 'ckd',
    'gdv', 'flavor', 'age_threshold', 'nsaid_cat', 'session', 'growth_plate', 'fear',
  ];

  test('场景 ≥14，覆盖 吃/药/训 三册核心 14 场景', () {
    expect(geoScenes.length, greaterThanOrEqualTo(14), reason: '场景不应少于核心 14 个');
    final keys = geoScenes.map((s) => s.key).toSet();
    expect(keys.containsAll(coreKeys), true);
    // key 唯一
    expect(keys.length, geoScenes.length, reason: '场景 key 有重复');
  });

  test('扩充场景：覆盖 品种/全生命周期/疾病/数学 新分类', () {
    final keys = geoScenes.map((s) => s.key).toSet();
    expect(
        keys.containsAll([
          'dog_sizes', 'cat_water', 'bcs', 'half_life', 'first_pass',
          'therapeutic_window', 'growth_curve', 'psi_curve',
          'life_timeline', 'neonatal', 'weaning', 'social_window', 'neuter_timing',
          'aging_threshold', 'senior_decline', 'qol', 'aftercare',
          'dog_breeds', 'cat_breeds', 'fip', 'parvo', 'heartworm', 'ringworm',
          // 第三批：营养 / 药代 / 训练数学 / 疾病
          'cat_macro', 'dog_protein', 'life_stage_energy', 'water_h12', 'cat_weight_h18',
          'liver_kidney_clear', 'infant_barrier', 'cat_glucuronide',
          'learning_curve', 'forgetting_curve', 'reward_rate', 'progression_load', 'deprivation_ban',
          'pyometra', 'flutd', 'hyperthyroid_cat', 'hip_dysplasia', 'tracheal_collapse', 'dog_cognitive',
          // 第四批：急症 / 季节体况 / 训练节律 / 疾病
          'heatstroke', 'hypoglycemia', 'seizure_first_aid', 'dyspnea', 'shock', 'anaphylaxis',
          'snakebite', 'bee_sting', 'electrocution', 'poisoning_fa',
          'season_mod', 'daily_ration', 'bcs_modifier', 'feed_timing', 'stop_gates',
          'review_cadence', 'seasonal_load', 'canine_diabetes', 'cat_asthma', 'pancreatitis',
          // 第四批：日常监测 / 饮食角色与禁忌 / 检查判读 / 多物种对照
          'monitor_rhythm', 'meal_roles', 'taboo_foods', 'water_ledger', 'feeding_plan',
          'water_low', 'litter_count', 'dry_matter', 'weight_trend',
          'age_bands_pt', 'vet_checkpoint', 'nsaid_steroid', 'route_bioavail', 'toxin_dose_dep',
          'reward_ratio', 'psi_zones', 'breed_trainability', 'lymphoma_dog', 'arthritis_manage',
          // 第五批：营养细节 / 免疫与驱虫 / 训练方法 / 品种与慢性病
          'fiber_roles', 'protein_quality', 'fat_energy', 'calcium_phosphorus', 'snack_budget',
          'picky_eater', 'vaccine_window', 'deworm_cycle', 'topical_oral',
          'crate_training', 'leash_manners', 'recall_training', 'social_checklist',
          'coat_types', 'brachycephalic', 'osteoarthritis', 'dental_stages', 'ckd_stages', 'itch_scale',
        ]),
        true,
        reason: '扩充场景缺失');
    // tab 分类前缀覆盖 吃/药/训/全/品/病/急
    final cats = geoScenes.map((s) => s.tab.split(' · ').first).toSet();
    expect(cats.containsAll(['吃', '药', '训', '全', '品', '病', '急']), true);
    // 总数已扩到 114
    expect(geoScenes.length, greaterThanOrEqualTo(114));
  });

  test('每个场景至少有一种几何基元', () {
    for (final s in geoScenes) {
      expect(s.prims.isNotEmpty, true, reason: '${s.key} 没有任何图元');
      expect(s.notes.isNotEmpty, true, reason: '${s.key} 没有说明卡');
    }
  });

  test('核心 14 场景保持 点/线/面 三基元齐备', () {
    for (final s in geoScenes.where((e) => coreKeys.contains(e.key))) {
      final kinds = s.prims.map((p) => p.kind).toSet();
      expect(kinds.contains(GeoKind.point), true, reason: '${s.key} 缺 点');
      expect(kinds.contains(GeoKind.line), true, reason: '${s.key} 缺 线');
      expect(kinds.contains(GeoKind.plane), true, reason: '${s.key} 缺 面');
    }
  });

  test('每条说明卡：为什么(body) + 怎么如此(how) + 来源(ref) 都非空且合法', () {
    final bookRef = RegExp(r'0[812]-|1[23]-|药疗|饲疗|相牧|常识|知识库| Regulation|法规');
    for (final s in geoScenes) {
      for (final n in s.notes) {
        expect(n.body.length > 15, true, reason: '${s.key}/${n.id} body 太短');
        expect(n.how.length > 15, true, reason: '${s.key}/${n.id} 缺"怎么如此"');
        expect(n.ref.contains(bookRef), true, reason: '${s.key}/${n.id} ref 来源不合法: ${n.ref}');
        expect(['v-red', 'v-amber', 'v-green', 'v-gray'].contains(n.vcls), true);
      }
    }
  });

  test('说明卡的 id 必须能在图元里找到对应（点/线/面/曲线/箭头）', () {
    for (final s in geoScenes) {
      final primIds = s.prims.map((p) => p.id).whereType<String>().toSet();
      for (final n in s.notes) {
        expect(primIds.contains(n.id), true, reason: '${s.key} 卡片 ${n.id} 没有对应图元');
      }
    }
  });

  test('几何基元坐标都在逻辑画布内（0..360 x 0..300），含曲线/箭头', () {
    for (final s in geoScenes) {
      for (final p in s.prims) {
        void chk(Offset o) {
          expect(o.dx >= 0 && o.dx <= kGeoW, true, reason: '${s.key} x 越界 ${o.dx}');
          expect(o.dy >= 0 && o.dy <= kGeoH, true, reason: '${s.key} y 越界 ${o.dy}');
        }

        if (p.kind == GeoKind.point || p.kind == GeoKind.text) chk(p.a);
        if (p.kind == GeoKind.line || p.kind == GeoKind.arrow) {
          chk(p.a);
          chk(p.b);
        }
        if (p.kind == GeoKind.plane || p.kind == GeoKind.curve) {
          for (final q in p.poly) {
            chk(q);
          }
        }
      }
    }
  });

  test('关键数值来自原文：牛磺酸 200 硬下限 / 400–600 目标带；热应激 28°C；UGT 3.5 倍', () {
    final taurine = geoScenes.firstWhere((s) => s.key == 'taurine');
    final tTxt = taurine.notes.map((n) => n.body + n.how + n.ref).join() + taurine.prims.map((p) => p.text).join();
    expect(tTxt.contains('200'), true);
    expect(tTxt.contains('400'), true);
    expect(tTxt.contains('600'), true);

    final heat = geoScenes.firstWhere((s) => s.key == 'heat');
    final hTxt = heat.notes.map((n) => n.body + n.how + n.ref).join() + heat.prims.map((p) => p.text).join();
    expect(hTxt.contains('28'), true);
    expect(hTxt.contains('THI'), true);

    final apap = geoScenes.firstWhere((s) => s.key == 'acetaminophen');
    final aTxt = apap.notes.map((n) => n.body + n.how + n.ref).join();
    expect(aTxt.contains('UGT'), true);
    expect(aTxt.contains('3.5'), true);
  });

  test('换粮场景：阶跃 vs 斜坡（斜率 ≤10%/日、7–10 天）', () {
    final sw = geoScenes.firstWhere((s) => s.key == 'switch');
    final txt = sw.notes.map((n) => n.body + n.how + n.ref).join();
    expect(txt.contains('阶跃'), true);
    expect(txt.contains('斜坡'), true);
    expect(txt.contains('10%'), true);
    expect(txt.contains('7–10'), true);
  });

  test('新增场景关键数值来自原文：CKD 60/80、GDV 35%/60、五味容差、8 月龄、13.8 min、12/18 月、阈值', () {
    String allOf(String key) {
      final s = geoScenes.firstWhere((e) => e.key == key);
      return s.notes.map((n) => n.body + n.how + n.ref).join() + s.prims.map((p) => p.text).join();
    }

    final ckd = allOf('ckd');
    expect(ckd.contains('60'), true);
    expect(ckd.contains('80'), true);
    expect(ckd.contains('湿粮'), true);

    final gdv = allOf('gdv');
    expect(gdv.contains('35%'), true);
    expect(gdv.contains('60'), true);
    expect(gdv.contains('200'), true);

    final flavor = allOf('flavor');
    expect(flavor.contains('I_CH'), true);
    expect(flavor.contains('0.06'), true);
    expect(flavor.contains('0.04'), true);

    final age = allOf('age_threshold');
    expect(age.contains('8 月龄'), true);
    expect(age.contains('F11'), true);

    final nsaid = allOf('nsaid_cat');
    expect(nsaid.contains('美洛昔康'), true);
    expect(nsaid.contains('慢性肾病'), true);

    final session = allOf('session');
    expect(session.contains('13.8'), true);
    expect(session.contains('L_phys'), true);
    expect(session.contains('L_att'), true);

    final growth = allOf('growth_plate');
    expect(growth.contains('12'), true);
    expect(growth.contains('18'), true);

    final fear = allOf('fear');
    expect(fear.contains('洪水法'), true);
    expect(fear.contains('脱敏'), true);
  });
}
