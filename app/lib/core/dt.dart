// 饲疗内核 DT · U-DTC（公众链路）
// 原文：12-饲疗 D.1.2 / D.1.3 / F.7.1 / F.7.2 / F.8.4 / F.8.5
// 纯函数：无 IO / 无时钟 / 无随机。

import 'dart:math' as math;

import 'hash.dart';
import 'models.dart';

double kPow(double x, double e) => math.pow(x, e).toDouble();

String _fmt1(double v) {
  final s = v.toStringAsFixed(1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

/// 五味索引：酸 苦 甘 辛 咸
const kFlavorKeys = ['sour', 'bitter', 'sweet', 'pungent', 'salty'];

class DtInput {
  final String species; // dog | cat
  final double weightKg;
  final String ageStage; // juvenile | adult | senior
  final bool neutered;
  final String bodyCondition; // thin | ideal | overweight
  final double? bcs; // 1..9（可空）
  final String currentFood; // kibble | homemade | mixed
  final String concern; // stool | weight | picky | stone | kidney | skin | joint | urinary | stress | none
  final String? currentFoodName;
  final String season; // none | spring | summer | autumn | winter
  final bool pregnant;
  final bool lactating;

  const DtInput({
    required this.species,
    required this.weightKg,
    this.ageStage = 'adult',
    this.neutered = false,
    this.bodyCondition = 'ideal',
    this.bcs,
    this.currentFood = 'kibble',
    this.concern = 'none',
    this.currentFoodName,
    this.season = 'none',
    this.pregnant = false,
    this.lactating = false,
  });

  Map<String, dynamic> toJson() => {
        'species': species,
        'weight_kg': weightKg,
        'age_stage': ageStage,
        'neutered': neutered,
        'body_condition': bodyCondition,
        'bcs': bcs,
        'current_food': currentFood,
        'concern': concern,
        if (currentFoodName != null) 'current_food_name': currentFoodName,
        if (season != 'none') 'season': season,
        if (pregnant) 'pregnant': true,
        if (lactating) 'lactating': true,
      };
}

class DtResult {
  final CardPayload payload;
  /// 供 golden 直接取的中间量（不进卡面）
  final double? dailyDmPctLow;
  final double? dailyDmPctHigh;
  final String sizeClass;
  final int transitionDays;
  final int transitionVPctPerDay;

  const DtResult({
    required this.payload,
    required this.dailyDmPctLow,
    required this.dailyDmPctHigh,
    required this.sizeClass,
    required this.transitionDays,
    required this.transitionVPctPerDay,
  });
}

// ── F.8.4 参考实现：I_CH / V_diet / flavor_check ─────────────────────────
// RecipeItem = (g, w, theta, flavors, feed_id)
// 分母规则：I_CH 分母不剔除「味—」；V_diet 分母剔除 flavors is None。

double ich(List<List<dynamic>> items) {
  var den = 0.0;
  var acc = 0.0;
  for (final it in items) {
    final g = (it[0] as num).toDouble();
    final w = (it[1] as num).toDouble();
    final t = (it[2] as num).toDouble();
    den += g * w;
    acc += g * w * t;
  }
  return den == 0 ? 0.0 : acc / den;
}

List<double>? vDiet(List<List<dynamic>> items) {
  final acc = List<double>.filled(5, 0.0);
  var den = 0.0;
  for (final it in items) {
    final g = (it[0] as num).toDouble();
    final w = (it[1] as num).toDouble();
    final f = it[3];
    if (f == null) continue;
    final fl = (f as List).map((e) => (e as num).toDouble()).toList();
    den += g * w;
    for (var k = 0; k < 5; k++) {
      acc[k] += g * w * fl[k];
    }
  }
  if (den == 0) return null;
  final v = acc.map((a) => a / den).toList();
  return v;
}

/// 返回 "deferred" / "PASS" / "FAIL:[...]"（原文 F.8.4）
String flavorCheck(List<double>? v, List<double>? group) {
  if (v == null || group == null) return 'deferred';
  const tol = [0.04, 0.04, 0.06, 0.04, 0.04]; // 酸苦甘辛咸；甘 ±0.06，其余 ±0.04
  final bad = <int>[];
  for (var k = 0; k < 5; k++) {
    final lo = group[k] - tol[k];
    final hi = group[k] + tol[k];
    if (!(v[k] >= (lo < 0 ? 0 : lo) && v[k] <= hi)) bad.add(k);
  }
  return bad.isEmpty ? 'PASS' : 'FAIL:$bad';
}

/// F.8.4 贝叶斯校准：先验 N(mu0, sig0^2) + 本地 n 观测（xbar, sig_obs）
/// 返回 [mu_post, sig_post]
List<double> bayesUpdate(double mu0, double sig0, int n, double xbar, double sigObs) {
  final prec = 1.0 / (sig0 * sig0) + n / (sigObs * sigObs);
  final mu = (mu0 / (sig0 * sig0) + n * xbar / (sigObs * sigObs)) / prec;
  final sig = kPow(prec, -0.5);
  return [mu, sig];
}


String _sizeClass(String species, double w) {
  if (species == 'cat') return 'cat';
  if (w < 10) return 'small';
  if (w <= 25) return 'medium';
  return 'large';
}

Map<String, dynamic> _classParams(String species, String size, Map<String, dynamic> params) {
  if (species == 'cat') return (params['cat'] as Map).cast<String, dynamic>();
  final dog = (params['dog'] as Map).cast<String, dynamic>();
  final sc = ((dog['size_classes'] as Map).cast<String, dynamic>())[size] as Map;
  return sc.cast<String, dynamic>();
}

String _verdictHeadline(String species, String size, String concern, String bodyCondition) {
  if (concern == 'kidney' && species == 'cat') {
    return '猫慢性肾病饲疗：以"养正"为主，优先湿粮与饮水，具体配方由兽医结合分期确定';
  }
  if (concern == 'stone') {
    return '有结石史：先按兽医处方粮/处方方案走，本卡片只给日常结构参考';
  }
  if (concern == 'urinary') {
    return '泌尿/排尿异常：先排查结晶、感染与梗阻；尿闭、血尿、努责立即急诊';
  }
  if (concern == 'skin') {
    return '皮肤/被毛问题：先保证优质蛋白与 ω-3，再排查跳蚤、食物与环境过敏';
  }
  if (concern == 'joint') {
    return '关节养护：控体重、防滑、适度缓步，补充料须兽医确认（尤其与止痛药同用）';
  }
  if (concern == 'stress') {
    return '应激/情志：先做环境丰容与稳定作息，换粮前先让环境稳定 7 天';
  }
  if (bodyCondition == 'overweight' || bodyCondition == 'thin') {
    return bodyCondition == 'overweight'
        ? '体况偏离理想（偏胖）：先按体重管理调整，持续异常请复诊'
        : '体况偏离理想（偏瘦）：先排查原因，少量多餐优质蛋白，持续下降请就医';
  }
  if (concern == 'weight' || concern == 'stool' || concern == 'picky') {
    return '可按"缓、平、养"调整日常结构；持续异常请复诊';
  }
  return '日常喂养结构：按物种与体型档给区间，不替代兽医诊疗';
}

DtResult dtCompute(DtInput input, Map<String, dynamic> params, {int ts = 0}) {
  final paramVersion = params['version'] as String? ?? 'dt-unknown';
  final species = input.species;
  final size = _sizeClass(species, input.weightKg);
  final cp = _classParams(species, size, params);
  final trans = ((params['transition'] as Map).cast<String, dynamic>())[species] as Map;
  final transitionDays =
      (((trans['days_min'] as num) + (trans['days_max'] as num)) / 2).round();
  final transitionV = (trans['v_max_pct_per_day'] as num).toInt();

  final dmRange = (cp['dm_pct_bw'] as List).map((e) => (e as num).toDouble()).toList();
  final meals = (cp['meals_per_day'] as List).map((e) => (e as num).toInt()).toList();

  final basis = <BasisItem>[];
  final actions = <ActionItem>[];

  // 谱系：缺项 = 默认
  final prov = <String, String>{
    'species': 'observed',
    'weight_kg': 'observed',
    'age_stage': 'default',
    'neutered': 'default',
    'body_condition': 'default',
    if (input.bcs == null) 'bcs': 'default',
    'current_food': 'default',
    'concern': 'default',
    if (input.season != 'none') 'season': 'observed',
    if (input.pregnant) 'pregnant': 'observed',
    if (input.lactating) 'lactating': 'observed',
  };

  // B2 红线先行：急症 / 中毒 / 猫拒食≥24h / 尿闭 → 一票转诊
  final emergency = <String>[];
  final taboo = ((params['taboo_foods'] as Map?)?.cast<String, dynamic>())?[species] as List?;
  final tabooNames = (taboo ?? const []).map((e) => ((e as Map)['name'] ?? '').toString()).where((e) => e.isNotEmpty).join('、');
  if (species == 'cat' && (input.concern == 'stone' || input.concern == 'urinary')) {
    emergency.add('排尿困难/无尿（尿闭）≥12 小时、血尿、呕吐 → 立即急诊，不要在家观察');
  }
  if (species == 'cat') {
    emergency.add('猫连续拒食 ≥24 小时 → 立即就医（脂肪肝风险）');
  }
  if (species == 'dog' && input.weightKg > 25) {
    emergency.add('突然腹部胀大、干呕无物、烦躁趴不下 → 疑似 GDV，立即急诊');
  }
  if (species == 'cat' && (input.bodyCondition == 'overweight' || input.concern == 'weight')) {
    emergency.add('猫减重期出现黄疸、呕吐、拒食 ≥24 小时或周减重 >2% → 立即停限饲并就医（肝脂沉积风险）');
  }
  emergency.add('持续呕吐/腹泻、误食禁忌食物（${tabooNames.isNotEmpty ? tabooNames : '洋葱/大蒜/葡萄/木糖醇等'}）→ 立即就医');
  emergency.add('抽搐、呼吸急促/舌头发紫、昏迷、疼痛 ≥7 分 → 立即急诊');

  // 四象 / 角色占比区间（原文 D.1.2 / D.1.3）
  final roles = (cp['roles'] as Map).cast<String, dynamic>();
  String rangeText(dynamic v) {
    final l = (v as List).map((e) => (e as num).toInt()).toList();
    return '${l[0]}–${l[1]}%';
  }

  // 体型档与人话
  final sizeLabel = species == 'cat' ? '家猫' : (cp['label'] as String);
  final roleLine =
      '君料（主粮蛋白）${rangeText(roles['jun'])}、臣料（谷薯类）${rangeText(roles['chen'])}、'
      '佐料（蔬果/鱼油/益生元）${rangeText(roles['zuo'])}、使料（益生菌/电解质）${rangeText(roles['shi'])}（按干物质占比）';

  actions.add(ActionItem(
    doThis: '按体型档定结构：$roleLine',
    when: '日常每一餐',
    whyRef: '12-饲疗 D.1.2 / D.1.3',
  ));

  // 换粮过渡（"缓"）
  actions.add(ActionItem(
    doThis: '换粮不骤换：$transitionDays 天左右过渡，每日新粮比例不超过 $transitionV%',
    when: '换粮第 1 天到第 $transitionDays 天',
    whyRef: '12-饲疗 F.7.1',
  ));
  actions.add(ActionItem(
    doThis: '每日分 ${meals[0]}–${meals[1]} 餐；定时定量，不自由采食',
    when: '每天',
    whyRef: '12-饲疗 D.1.2 / D.1.3',
  ));

  // 换粮参考日程（原文 F.7.1 / 换粮过渡表）
  final sched = (params['transition'] as Map)['schedule'] as List?;
  if (sched != null && sched.isNotEmpty) {
    final st = sched.map((e) {
      final m = (e as Map).cast<String, dynamic>();
      return '第${m['day']}天 旧${m['old_pct']}%/新${m['new_pct']}%';
    }).join(' → ');
    actions.add(ActionItem(
      doThis: '换粮参考日程：$st（犬例；猫按 $transitionDays 天、每日新粮 ≤$transitionV% 递减旧粮）',
      when: '换粮第 1 天到第 $transitionDays 天',
      whyRef: '12-饲疗 F.7.1 / 换粮过渡表',
    ));
  }

  // 能量 / 干物质 / 饮水（按体重折算；原文 D.1.2 / D.1.3 / 1.1.1）
  final rer = 70 * kPow(input.weightKg, 0.75);
  final dmLo = input.weightKg * dmRange[0] * 10; // %BW × kg → g DM
  final dmHi = input.weightKg * dmRange[1] * 10;
  actions.add(ActionItem(
    doThis:
        '每日干物质参考：约 ${dmLo.round()}–${dmHi.round()} g（DM ${_fmt1(dmRange[0])}–${_fmt1(dmRange[1])}% BW）；'
        '静息代谢 ≈ ${rer.round()} kcal/天（70×W^0.75）',
    when: '每天',
    whyRef: '12-饲疗 D.1.2 / D.1.3 / F.6.1；08-药疗 1.1.1',
  ));
  final water = (params['water'] as Map?)?.cast<String, dynamic>();
  if (water != null) {
    if (species == 'cat' && input.concern == 'kidney') {
      final earlyMin = (water['cat_ckd_early_min_ml_per_kg'] as num?)?.toInt() ?? 60;
      final lateMin = (water['cat_ckd_late_min_ml_per_kg'] as num?)?.toInt() ?? 80;
      actions.add(ActionItem(
        doThis:
            '饮水：至少 ${(input.weightKg * earlyMin).round()} ml/日（>$earlyMin ml/kg·日）；'
            '晚期至少 ${(input.weightKg * lateMin).round()} ml/日（>$lateMin ml/kg·日）；湿粮 >50%，多放水碗/流动水；日尿团 ≥3–4 个',
        when: '每天',
        whyRef: '12-饲疗 D.1.3.1 / F.6.2 / H12',
      ));
    } else {
      List<int> r;
      String kind;
      if (species == 'dog') {
        r = (water['dog_ml_per_kg'] as List).map((e) => (e as num).toInt()).toList();
        kind = '犬';
      } else if (input.currentFood == 'wet') {
        r = (water['cat_wet_ml_per_kg'] as List).map((e) => (e as num).toInt()).toList();
        kind = '猫·湿粮为主';
      } else if (input.currentFood == 'mixed') {
        r = const [40, 60];
        kind = '猫·混喂';
      } else {
        r = (water['cat_dry_ml_per_kg'] as List).map((e) => (e as num).toInt()).toList();
        kind = '猫·干粮为主';
      }
      actions.add(ActionItem(
        doThis:
            '饮水（$kind）：约 ${(input.weightKg * r[0]).round()}–${(input.weightKg * r[1]).round()} ml/日'
            '（${r[0]}–${r[1]} ml/kg·日）；自由饮水；猫观察日尿团 ≥3–4 个',
        when: '每天',
        whyRef: '12-饲疗 D.1.2.1 / D.1.3.1 / H12',
      ));
    }
  }

  // 年龄阶段修正（F.6.1）
  final mods = (params['modifiers'] as Map?)?.cast<String, dynamic>();
  final ageMods = (mods?['age_stage'] as Map?)?.cast<String, dynamic>();
  final ageMod = (ageMods?[input.ageStage] as Map?)?.cast<String, dynamic>();
  if (input.ageStage != 'adult' && ageMod != null) {
    actions.add(ActionItem(
      doThis: '${ageMod['note']}',
      when: input.ageStage == 'juvenile' ? '幼年期' : '老年期',
      whyRef: (ageMod['ref'] as String?) ?? '12-饲疗 F.6.1',
    ));
    basis.add(BasisItem(
      ref: (ageMod['ref'] as String?) ?? '12-饲疗 F.6.1',
      param: '生命阶段修正（${ageMod['label']}）',
      grade: Grade.c,
    ));
  }

  // 体况 / BCS（F.6.2 / H18）
  final bcsEff = input.bcs ?? (input.bodyCondition == 'thin' ? 3.0 : (input.bodyCondition == 'overweight' ? 7.0 : 4.5));
  final isOver = input.bodyCondition == 'overweight' || bcsEff >= 6;
  final isThin = input.bodyCondition == 'thin' || bcsEff <= 3;
  final condMods = (mods?['body_condition'] as Map?)?.cast<String, dynamic>();
  if (isOver) {
    final note = (condMods?['overweight'] as Map?)?['note'] ?? '偏胖：定时定量、禁自由采食、纤维↑、甘味↓';
    actions.add(ActionItem(
      doThis: '$note（当前 BCS 约 ${_fmt1(bcsEff)}/9）',
      when: '每天/每周称重',
      whyRef: species == 'cat' ? '12-饲疗 F.6.2 / H18 / E.9.3' : '12-饲疗 F.6.2',
    ));
    if (species == 'cat') {
      basis.add(const BasisItem(
        ref: '12-饲疗 F.7.2 H18',
        param: '猫减重 0.5–1%/周，硬上限 2%/周；禁绝食；周减重>2% 停限饲并转诊',
        grade: Grade.b,
      ));
    }
  } else if (isThin) {
    final note = (condMods?['thin'] as Map?)?['note'] ?? '偏瘦：先查原因，增加能量与优质蛋白，少量多餐';
    actions.add(ActionItem(
      doThis: '$note（当前 BCS 约 ${_fmt1(bcsEff)}/9）',
      when: '每天',
      whyRef: '12-饲疗 D.1.2.1 / F.6.2',
    ));
  }

  // 关切专项（原文 D.1.2 / D.1.3 / F.6.2 / E.9）
  if (species == 'cat' && input.concern == 'kidney') {
    final ckd = (params['ckd'] as Map?)?.cast<String, dynamic>();
    if (ckd != null) {
      final e = (ckd['early'] as Map).cast<String, dynamic>();
      final l = (ckd['late'] as Map).cast<String, dynamic>();
      actions.add(ActionItem(
        doThis:
            '猫 CKD 饲疗（须兽医结合 SDMA/肌酐分期）：早期 磷<${e['phosphorus_pct_dm_max']}% DM、蛋白 ${(e['protein_pct_dm'] as List).join('–')}% DM、水 >${e['water_ml_per_kg_min']} ml/kg·日；'
            '晚期 磷<${l['phosphorus_pct_dm_max']}% DM、蛋白 ${(l['protein_pct_dm'] as List).join('–')}% DM、水 >${l['water_ml_per_kg_min']} ml/kg·日；偏凉平',
        when: '每天',
        whyRef: '12-饲疗 D.1.3.1 / F.6.2',
      ));
    }
  }
  if (input.concern == 'stone' || input.concern == 'urinary') {
    actions.add(const ActionItem(
      doThis: '先按兽医处方粮/处方方案走；保证饮水、湿粮 >50%、多放水碗；不要自行长期用酸化处方粮（非结晶性 FIC 适用性须兽医确认）',
      when: '每天',
      whyRef: '12-饲疗 E.9.4 / F.6.2',
    ));
  }
  if (input.concern == 'stool') {
    actions.add(const ActionItem(
      doThis: '软便/消化：先排查寄生虫、换粮过快与食物不耐受；缓养型、益生菌加量；7–10 天过渡；持续 >24–48 小时或伴呕吐/精神差就医',
      when: '每天',
      whyRef: '12-饲疗 F.6.2 / F.7.1',
    ));
  }
  if (input.concern == 'weight') {
    actions.add(ActionItem(
      doThis: species == 'cat'
          ? '体重管理：定时定量、禁自由采食；减重 0.5–1%/周（硬上限 2%/周，H18），禁绝食；每周同秤同时段称重'
          : '体重管理：定时定量、禁自由采食、纤维↑、甘味↓；每周称重；减重方案请兽医确认',
      when: '每天/每周',
      whyRef: '12-饲疗 F.6.2 / H18',
    ));
  }
  if (input.concern == 'picky') {
    actions.add(const ActionItem(
      doThis: '挑食：定时定量，20–30 分钟撤碗；不要用零食替代正餐；猫拒食 ≥24 小时立即就医；排查牙病/应激',
      when: '每天',
      whyRef: '12-饲疗 D.1.3.1 / 红线',
    ));
  }
  if (input.concern == 'skin') {
    actions.add(const ActionItem(
      doThis: '皮肤/被毛：保证优质蛋白与 ω-3 鱼油（凉润·佐）；排查跳蚤/食物过敏/环境；持续瘙痒、脱毛、红疹就医',
      when: '每天',
      whyRef: '12-饲疗 D.1.2.1 / F.5.1',
    ));
  }
  if (input.concern == 'joint') {
    actions.add(const ActionItem(
      doThis: '关节养护：控体重、防滑地面、每日缓步；大型犬可加鱼油/绿贻贝/姜黄（姜黄与 NSAID 联用须兽医确认）；跛行加重就医',
      when: '每天',
      whyRef: '12-饲疗 D.1.2.1 关节养正 / E.9.2',
    ));
  }
  if (input.concern == 'stress') {
    actions.add(const ActionItem(
      doThis: '应激/情志：环境丰容先行 7 天稳定后再换粮（H22）；提供躲避处/垂直空间；猫砂盆 n+1、日清 2 次；两猫分区分食具；持续躲藏/过度舔毛/拒食就医',
      when: '每天',
      whyRef: '12-饲疗 E.9.4 / F.7.2 H22',
    ));
  }

  // 季节修正（F.6.3）
  final seasonMods = (mods?['season'] as Map?)?.cast<String, dynamic>();
  final seasonMod = (seasonMods?[input.season] as Map?)?.cast<String, dynamic>();
  if (input.season != 'none' && seasonMod != null) {
    actions.add(ActionItem(
      doThis: '季节（${seasonMod['label']}·养${seasonMod['organ']}）：${seasonMod['note']}',
      when: '当前季节',
      whyRef: (seasonMod['ref'] as String?) ?? '12-饲疗 F.6.3',
    ));
    basis.add(BasisItem(
      ref: (seasonMod['ref'] as String?) ?? '12-饲疗 F.6.3',
      param: '季节修正（${seasonMod['label']}）：I_CH δ=${seasonMod['ich_delta']}；日粮量 ${(seasonMod['dmi_pct'] as List).join('~')}%',
      grade: Grade.c,
    ));
  }

  // 妊娠 / 泌乳（F.6.1 / H17）
  if (input.pregnant || input.lactating) {
    actions.add(ActionItem(
      doThis: input.pregnant
          ? '妊娠期：能量与蛋白需求↑（后期 DMI×1.1–1.3、CP×1.2–1.3）；妊娠禁忌本草命中=0（H17）；辛温使料限量；具体配方由兽医确认'
          : '泌乳期：能量×2.5–4（高产）/蛋白×1.4–1.6；保证饮水与钙磷；具体配方由兽医确认',
      when: '当前阶段',
      whyRef: '12-饲疗 F.6.1 / H17',
    ));
    basis.add(const BasisItem(
      ref: '12-饲疗 F.6.1 / H17',
      param: '妊娠/泌乳修正；妊娠禁忌本草命中=0；辛温使料限量',
      grade: Grade.c,
    ));
  }

  // 食材推荐（按物种/体型/关切筛选；D.1.2.1 / D.1.3.1 / F.5.1）
  final foodsMap = (params['foods'] as Map?)?.cast<String, dynamic>();
  final foodKey = species == 'cat' ? 'cat' : 'dog_$size';
  final rawFoods = (foodsMap?[foodKey] as List?) ?? const [];
  final wantedTags = <String>{
    'general',
    if (input.concern != 'none') input.concern,
    if (input.ageStage == 'senior') 'senior',
    if (input.season == 'winter') 'winter',
  };
  final tagged = <Map>[];
  final general = <Map>[];
  for (final f in rawFoods) {
    final m = (f as Map).cast<String, dynamic>();
    final tags = (m['tags'] as List?)?.map((e) => e.toString()).toSet() ?? const <String>{};
    if (tags.isEmpty) {
      general.add(m);
    } else if (tags.any(wantedTags.contains)) {
      tagged.add(m);
    }
  }
  final shownFoods = [...tagged, ...general].take(6).toList();
  if (shownFoods.isNotEmpty) {
    final txt = shownFoods
        .map((m) => '${m['name']}（${m['flavor']}·${m['role']} ${m['share']}）')
        .join('；');
    actions.add(ActionItem(
      doThis: '本档推荐食材（性味·角色·占比）：$txt',
      when: '日常配餐',
      whyRef: species == 'cat' ? '12-饲疗 D.1.3.1 / F.5.1' : '12-饲疗 D.1.2.1 / F.5.1',
    ));
  }

  // 五味目标向量（F.5.5）
  final fg = (params['flavor_groups'] as Map?)?.cast<String, dynamic>();
  final groups = (fg?['groups'] as Map?)?.cast<String, dynamic>();
  if (fg != null && groups != null) {
    String gkey;
    if (species == 'cat') {
      if (input.concern == 'kidney') {
        gkey = 'G10';
      } else if (input.concern == 'urinary' || input.concern == 'stress') {
        gkey = 'G10b';
      } else if (isOver || input.concern == 'weight') {
        gkey = 'G11';
      } else {
        gkey = 'G8';
      }
    } else {
      if (input.ageStage == 'senior' || input.season == 'winter' || input.concern == 'joint') {
        gkey = 'G7';
      } else {
        gkey = 'G6';
      }
    }
    final g = (groups[gkey] as Map?)?.cast<String, dynamic>();
    if (g != null) {
      final v = (g['v'] as List).map((e) => (e as num).toDouble()).toList();
      const labels = ['酸', '苦', '甘', '辛', '咸'];
      final vec = List.generate(5, (i) => '${labels[i]} ${v[i].toStringAsFixed(2)}').join(' / ');
      actions.add(ActionItem(
        doThis: '五味目标（$gkey ${g['name']}）：$vec（容差：甘±0.06，酸苦辛咸±0.04；按干物质占比，味—添加剂不计）',
        when: '配餐核算',
        whyRef: '12-饲疗 F.5.5',
      ));
      basis.add(BasisItem(
        ref: '12-饲疗 F.5.5',
        param: '五味目标向量 $gkey：$vec',
        grade: Grade.c,
      ));
    }
  }

  // 监测节律（E.9 / F.6）
  actions.add(const ActionItem(
    doThis: '监测：日看采食/粪便/饮水/精神；周称体重、BCS、被毛与行为；月复评（肾病/减重猫加 SDMA）',
    when: '日常/每周/每月',
    whyRef: '12-饲疗 E.9 / F.6',
  ));

  // 大型犬 GDV 专项（原文 D.1.2.1 大型犬）
  if (species == 'dog' && size == 'large' && cp['gdv'] != null) {
    final gdv = (cp['gdv'] as Map).cast<String, dynamic>();
    actions.add(ActionItem(
      doThis:
          '防胃扭转（GDV）：单次喂量 <${gdv['single_meal_max_pct']}% 日粮；饭后 ${gdv['exercise_gap_min']} 分钟内不剧烈运动；'
          '饭后即刻饮水 <${gdv['immediate_water_max_ml']} ml；少喂产气/发酵食物',
      when: '每一餐',
      whyRef: '12-饲疗 D.1.2.1 大型犬 GDV 风险控制',
    ));
    basis.add(const BasisItem(
      ref: '12-饲疗 D.1.2.1',
      param: '大型犬 GDV 风险控制（单次<35%、饭后运动>60min）',
      grade: Grade.c,
    ));
  }

  // 猫硬约束（H04）
  if (species == 'cat') {
    final hl = (params['cat'] as Map).cast<String, dynamic>()['hard_limits'] as Map;
    final tMin = hl['taurine_mg_per_day_min'];
    final carbsMax = hl['carbs_pct_dm_max'];
    actions.add(ActionItem(
      doThis: '猫必须保证牛磺酸 ≥${tMin} mg/日（目标 400–600）；碳水 <${carbsMax}% DM；优先湿粮（>50%）补水',
      when: '每天',
      whyRef: '12-饲疗 F.7.2 H04 / D.1.3.1',
    ));
    basis.add(BasisItem(
      ref: '12-饲疗 F.7.2 H04',
      param: '猫牛磺酸硬下限 ${tMin}mg/日；AA；预成型 VitA；碳水 <${carbsMax}%DM',
      grade: Grade.b,
    ));
  }

  // 湿粮/饮水建议（猫）
  if (species == 'cat' && (input.concern == 'kidney' || input.currentFood == 'kibble')) {
    actions.add(ActionItem(
      doThis: '增加饮水：湿粮比例 >50%，多放几个水碗、流动水；观察日尿团 ≥3–4 个',
      when: '每天',
      whyRef: '12-饲疗 D.1.3.1 湿粮比例建议 / 饮水参数',
    ));
  }

  // 红线（饲疗原文 2853 例〔9〕）
  actions.add(ActionItem(
    doThis: '出现以下情况立即就医：急性腹胀腹痛、后肢瘫、拒食 ≥24 小时、疼痛 ≥7 分',
    when: '随时',
    whyRef: '12-饲疗 例〔9〕红线',
  ));

  // 依据（置信级 C：犬猫参数本地校准前为 C；体系无 A 级）
  basis.add(BasisItem(
    ref: cp['ref'] as String? ?? '12-饲疗 D.1',
    param: '$sizeLabel：君/臣/佐/使角色占比区间 ${rangeText(roles['jun'])} / ${rangeText(roles['chen'])} / ${rangeText(roles['zuo'])} / ${rangeText(roles['shi'])}',
    value: 'DM ${dmRange[0]}–${dmRange[1]}% BW',
    grade: Grade.c,
  ));
  basis.add(BasisItem(
    ref: '12-饲疗 F.7.1',
    param: '犬换粮 7–10 d、10%/日；猫 7–14 d、8%/日',
    grade: Grade.b,
  ));
  if (input.concern == 'kidney') {
    basis.add(const BasisItem(
      ref: '12-饲疗 D.1.3.1 猫 CKD 专属饲疗',
      param: '猫 CKD 分期参数表（早期/晚期），需兽医结合 SDMA/肌酐分期',
      grade: Grade.c,
    ));
  }

  // 处置级别
  VerdictLevel level;
  String headline;
  final yellowConcerns = {
    'stone', 'stool', 'weight', 'picky', 'kidney', 'skin', 'joint', 'urinary', 'stress',
  };
  if (emergency.any((e) => input.concern == 'emergency')) {
    level = VerdictLevel.red;
    headline = '急症：立即就医，不要在家处理';
  } else if (yellowConcerns.contains(input.concern) ||
      (input.concern == 'kidney' && species == 'cat') ||
      isOver ||
      isThin) {
    level = VerdictLevel.yellow;
    headline = _verdictHeadline(species, size, input.concern, isOver ? 'overweight' : (isThin ? 'thin' : input.bodyCondition));
  } else {
    level = VerdictLevel.green;
    headline = _verdictHeadline(species, size, input.concern, input.bodyCondition);
  }

  final inputJson = input.toJson();
  final inputHash = hashOf({'input': inputJson, 'param': paramVersion});
  final payloadNoHash = {
    'meta': {
      'ts': ts,
      'module': 'DT',
      'kernel_version': kKernelVersion,
      'param_pack_version': paramVersion,
      'schema_version': kSchemaVersion,
    },
    'verdict': {
      'level': verdictName(level),
      'headline': headline,
      'redlines': emergency,
    },
    'actions': actions.map((a) => a.toJson()).toList(),
    'basis': basis.map((b) => b.toJson()).toList(),
    'provenance': prov,
    'input_hash': inputHash,
  };
  final payloadHash = hashOf(payloadNoHash);

  final payload = CardPayload(
    module: 'DT',
    cardId: 'DT-${inputHash.substring(0, 10)}',
    ts: ts,
    level: level,
    headline: headline,
    redlines: emergency,
    gates: const {},
    actions: actions,
    basis: basis,
    provenance: Provenance(prov),
    kernelVersion: kKernelVersion,
    paramVersion: paramVersion,
    schemaVersion: kSchemaVersion,
    inputHash: inputHash,
    payloadHash: payloadHash,
  );

  return DtResult(
    payload: payload,
    dailyDmPctLow: dmRange[0],
    dailyDmPctHigh: dmRange[1],
    sizeClass: size,
    transitionDays: transitionDays,
    transitionVPctPerDay: transitionV,
  );
}
