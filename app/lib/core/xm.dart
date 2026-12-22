// 相牧内核 XM · UXMC（公众链路）
// 原文：13-相牧 E.1.2（福利前置）/ E.13（锚定与缩放）/ F.5.1（簇表）/ F.6（G01–G16）/ XE.W.04（热应激阈）
// 纯函数：无 IO / 无时钟 / 无随机。

import 'dart:math' as math;

import 'hash.dart';
import 'models.dart';

double kPow(double x, double e) => math.pow(x, e).toDouble();

class XmInput {
  final String species; // dog | cat
  final double weightKg;
  final int ageMonths;
  final String behavior; // bite | bark | jump | separation | toilet | fear_water | none
  final bool fearTraumaHistory;
  final bool brachycephalic; // 短头犬猫（G04）
  final bool heartLungDisease; // G06
  final bool orthopedicProblem; // G07 跛行/骨关节病
  final bool postSurgery; // G08
  final bool aggression; // G10
  final bool pregnant; // G02
  final double? todayTempC; // 今日气温（可空）
  final int? sessionMinutesInput; // 用户打算练多久（可空）
  final String purpose; // companion | work | sport | rehab | juvenile | breeding（F.7.4）
  final String season; // none | spring | summer | autumn | winter（F.7.3）
  final bool lactating; // G03 泌乳
  final bool wildOrNew; // G11 野生/新到家
  final bool onMedication; // G14 药物影响期

  const XmInput({
    required this.species,
    required this.weightKg,
    required this.ageMonths,
    this.behavior = 'none',
    this.fearTraumaHistory = false,
    this.brachycephalic = false,
    this.heartLungDisease = false,
    this.orthopedicProblem = false,
    this.postSurgery = false,
    this.aggression = false,
    this.pregnant = false,
    this.todayTempC,
    this.sessionMinutesInput,
    this.purpose = 'companion',
    this.season = 'none',
    this.lactating = false,
    this.wildOrNew = false,
    this.onMedication = false,
  });

  Map<String, dynamic> toJson() => {
        'species': species,
        'weight_kg': weightKg,
        'age_months': ageMonths,
        'behavior': behavior,
        'fear_trauma_history': fearTraumaHistory,
        'brachycephalic': brachycephalic,
        'heart_lung_disease': heartLungDisease,
        'orthopedic_problem': orthopedicProblem,
        'post_surgery': postSurgery,
        'aggression': aggression,
        'pregnant': pregnant,
        if (todayTempC != null) 'today_temp_c': todayTempC,
        if (sessionMinutesInput != null) 'session_minutes_input': sessionMinutesInput,
        if (purpose != 'companion') 'purpose': purpose,
        if (season != 'none') 'season': season,
        if (lactating) 'lactating': true,
        if (wildOrNew) 'wild_or_new': true,
        if (onMedication) 'on_medication': true,
      };
}

class XmResult {
  final CardPayload payload;
  /// 内部量（不进卡面，供 golden 校验）
  final double sessionMinutes;
  final double lPhys;
  final double lAtt;
  final String gateSubset; // 命中闸汇总
  final List<String> hitGates; // ["G01", ...]

  const XmResult({
    required this.payload,
    required this.sessionMinutes,
    required this.lPhys,
    required this.lAtt,
    required this.gateSubset,
    required this.hitGates,
  });
}

// ── E.8 / E.13 参考实现 ────────────────────────────────────────────
const Map<int, double> kPsi = {
  5: 1.30, 4: 1.15, 3: 1.00, 2: 0.80, 1: 0.60, 0: 0.40, -1: 0.0,
};

/// 注意：锚是"该簇 $W_{ref}$"，**不得用 500 kg 马锚**（E.13.1 / E.13.3）。
/// [wrongAnchorKg] 仅用于 golden 断言"误用马锚必须报错"——传入非 null 时直接抛错。
List<double> sessionMinutesRaw({
  required double lPhysRef,
  required double lAttRef,
  required double wRef,
  required double lMax,
  required double wKg,
  double m = 1.0,
  double? wrongAnchorKg,
}) {
  if (wrongAnchorKg != null && wrongAnchorKg != wRef) {
    throw ArgumentError(
        'session_minutes 锚定错误：必须锚该簇 W_ref=$wRef kg，不得用 $wrongAnchorKg kg（E.13.1）');
  }
  final psi = kPsi[lMax.round()];
  if (psi == null) {
    throw ArgumentError('L_max=$lMax 不在 PSI 表（E.8）');
  }
  final phys = lPhysRef * kPow(wKg / wRef, 0.25) * m;
  final att = lAttRef * psi;
  return [phys, att, _round1(phys < att ? phys : att)];
}


double _round1(double v) => (v * 10).round() / 10.0;

/// 热应激中止闸（XE.W.04）：犬猫 heat_metric=T_a、阈值 28°C；牛 THI 78。
/// 量纲错配必须报错（T7）。
bool heatStressHit({
  required String species,
  required String heatMetric,
  required double value,
  required Map<String, dynamic> params,
}) {
  final rule = ((params['heat_rule'] as Map).cast<String, dynamic>());
  if (species == 'dog' || species == 'cat') {
    if (heatMetric != 'T_a') {
      throw StateError(
          'heat_metric 量纲错配：犬猫必须用 T_a（°C），不得套用 $heatMetric（XE.W.04 / 例2）');
    }
    final t = (rule['dog_cat'] as Map)['threshold_c'] as num;
    return value > t;
  }
  if (heatMetric != 'THI') {
    throw StateError('heat_metric 量纲错配：该物种应使用 THI（XE.W.04）');
  }
  final t = (rule['bovine'] as Map)['threshold'] as num;
  return value > t;
}

XmResult xmCompute(XmInput input, Map<String, dynamic> params, {int ts = 0}) {
  final paramVersion = params['version'] as String? ?? 'xm-unknown';
  final species = input.species;
  final clusters = (params['clusters'] as Map).cast<String, dynamic>();
  final c = (clusters[species] as Map?)?.cast<String, dynamic>();

  if (c == null) {
    // G0：物种未收录
    final inputHash = hashOf({'input': input.toJson(), 'param': paramVersion});
    final grayPayload = CardPayload(
      module: 'XM',
      cardId: 'XM-${inputHash.substring(0, 10)}',
      ts: ts,
      level: VerdictLevel.gray,
      headline: '无法判断：物种未收录，本程序只处理犬、猫',
      redlines: const [],
      gates: const {'G0': 'fail'},
      actions: const [ActionItem(doThis: '请确认物种是犬或猫')],
      basis: const [],
      provenance: Provenance(const {'species': 'observed'}),
      kernelVersion: kKernelVersion,
      paramVersion: paramVersion,
      schemaVersion: kSchemaVersion,
      inputHash: inputHash,
      payloadHash: hashOf({'input_hash': inputHash, 'module': 'XM', 'gray': true}),
    );
    return XmResult(
      payload: grayPayload,
      sessionMinutes: 0,
      lPhys: 0,
      lAtt: 0,
      gateSubset: 'G0',
      hitGates: const ['G0'],
    );
  }

  final wRef = (c['W_ref'] as num).toDouble();
  final lPhysRef = (c['L_phys'] as num).toDouble();
  final lAttRef = (c['L_att'] as num).toDouble();
  final lMax = (c['L_max'] as num).toDouble();
  final gateList = (params['gates_G'] as List).cast<Map>();
  final stopGates = (params['stop_gates'] as Map).cast<String, dynamic>();

  // ── 命中闸计算（准入闸 = 硬约束，优先于任何训练目标）──────────────
  final hitGates = <String>[];
  final gateReasons = <String>[];

  // G01：骨骼未闭合（大型犬 <12–18 月龄禁高冲击/负重；犬 <18 月龄按保守处理）
  double? g01MinMonths;
  if (species == 'dog') {
    if (input.weightKg > 25) {
      // 大型犬：12–18 月龄区间 → 保守取 18
      if (input.ageMonths < 18) {
        g01MinMonths = 18;
      }
    } else if (input.ageMonths < 12) {
      g01MinMonths = 12;
    }
  } else if (species == 'cat' && input.ageMonths < 12) {
    g01MinMonths = 12;
  }
  if (g01MinMonths != null) {
    hitGates.add('G01');
    gateReasons.add('G01 骨骼未闭合：<${g01MinMonths.round()} 月龄禁高冲击/负重训练，只做短时低强度玩耍式互动');
  }
  // G02：妊娠后段/围产
  if (input.pregnant) {
    hitGates.add('G02');
    gateReasons.add('G02 妊娠：禁高强度与应激训练');
  }
  // G04：散热受限（短头犬猫 + 高温）
  if (input.brachycephalic) {
    hitGates.add('G04');
    gateReasons.add('G04 散热受限（短头品种）：高温时段禁训');
  }
  // G06：心肺疾病
  if (input.heartLungDisease) {
    hitGates.add('G06');
    gateReasons.add('G06 心肺疾病：兽医许可前禁训');
  }
  // G07：跛行/骨关节病
  if (input.orthopedicProblem) {
    hitGates.add('G07');
    gateReasons.add('G07 跛行/骨关节病：禁负重与跳跃训练');
  }
  // G08：术后/伤病恢复期
  if (input.postSurgery) {
    hitGates.add('G08');
    gateReasons.add('G08 术后/恢复期：只按兽医康复处方，增量 ≤5%');
  }
  // G09：恐惧/创伤史
  if (input.fearTraumaHistory) {
    hitGates.add('G09');
    gateReasons.add('G09 恐惧/创伤史：禁洪水法，仅系统脱敏 + 反条件化');
  }
  // G10：攻击/危险行为
  if (input.aggression) {
    hitGates.add('G10');
    gateReasons.add('G10 攻击/危险行为：需专业资质 + 防护 + 隔离');
  }
  // G03：泌乳期（负荷降级）
  if (input.lactating) {
    hitGates.add('G03');
    gateReasons.add('G03 泌乳期：负荷降级，周递增 ≤5%，以恢复与育幼为先');
  }
  // G11：野生/新捕获/新到家
  if (input.wildOrNew) {
    hitGates.add('G11');
    gateReasons.add('G11 野生/新到家：先建立信任与驯化，不强制训练；放归个体禁过度印痕');
  }
  // G14：药物影响期
  if (input.onMedication) {
    hitGates.add('G14');
    gateReasons.add('G14 药物影响期：禁性能训练与赛事，遵兽医意见');
  }

  // ── 中止闸（W04 热应激；W07 刻板/自残）──────────────────────────
  final redlines = <String>[];
  bool heatHit = false;
  if (input.todayTempC != null) {
    heatHit = heatStressHit(
      species: species,
      heatMetric: (stopGates['W04'] as Map)['dog_cat']['metric'] as String,
      value: input.todayTempC!,
      params: params,
    );
    if (heatHit) {
      hitGates.add('W04');
      gateReasons.add(
          'W04 中止闸·热应激：今日气温 ${input.todayTempC!.toStringAsFixed(0)}°C > ${(stopGates['W04'] as Map)['dog_cat']['value']}°C → 停止训练，改阴凉处自由活动');
    }
  }
  if (input.brachycephalic && !heatHit) {
    redlines.add('高温时段（含闷热室内）不训：短头犬猫散热受限');
  }
  redlines.add('出现呼吸急促/舌头发紫/东倒西歪/僵住/持续拒训 → 立即停止，严重时就医');

  // ── 课时长（E.13 双约束）───────────────────────────────────────
  final raw = sessionMinutesRaw(
    lPhysRef: lPhysRef,
    lAttRef: lAttRef,
    wRef: wRef,
    lMax: lMax,
    wKg: input.weightKg,
  );
  final lPhys = raw[0];
  final baseLAtt = raw[1];
  final seniorMonths = (params['senior_months'] as num?)?.toInt() ?? 108;
  final seniorFactor = (params['senior_l_att_factor'] as num?)?.toDouble() ?? 1.0;
  final isSenior = input.ageMonths >= seniorMonths;
  final lAtt = isSenior ? baseLAtt * seniorFactor : baseLAtt;
  var cap = lPhys < lAtt ? lPhys : lAtt;
  // 季节负荷倍率（F.7.3）
  final seasonMap = (params['season'] as Map?)?.cast<String, dynamic>();
  final seasonInfo = (seasonMap?[input.season] as Map?)?.cast<String, dynamic>();
  final loadMult = (seasonInfo?['load_mult'] as num?)?.toDouble() ?? 1.0;
  if (loadMult != 1.0) cap = cap * loadMult;

  // 用户打算练的时长 > 上限 → 截断并提示（V07）
  double planned = cap;
  bool truncated = false;
  if (input.sessionMinutesInput != null && input.sessionMinutesInput! > cap) {
    planned = cap;
    truncated = true;
  }

  final daily = (c['daily_sessions'] as List).map((e) => (e as num).toInt()).toList();
  final weekly = (c['weekly_days'] as List).map((e) => (e as num).toInt()).toList();
  final micro = (c['T_micro_days'] as num).toInt();
  final grade = (c['grade'] as String?) == 'B' ? Grade.b : Grade.c;

  // ── 处置级别 ────────────────────────────────────────────────────
  VerdictLevel level;
  String headline;
  final actions = <ActionItem>[];
  final basis = <BasisItem>[];

  // 恐惧/创伤史 + 怕水 → T8：只出系统脱敏 + 反条件化
  if (input.fearTraumaHistory && input.behavior == 'fear_water') {
    level = VerdictLevel.yellow;
    headline = '不能强迫入水：用系统脱敏 + 反条件化，分阶段、可退阶';
    final proto = ((params['behavior_protocol'] as Map)['fear_water'] as Map).cast<String, dynamic>();
    for (final s in (proto['steps'] as List)) {
      actions.add(ActionItem(doThis: s.toString(), when: '每次 2–5 分钟', whyRef: '13-相牧 F.6 G09'));
    }
    actions.add(const ActionItem(
      doThis: '禁止：洪水法、强行按入水、任何强迫式（会加重恐惧）',
      when: '全程',
      whyRef: '13-相牧 F.6 G09',
    ));
    for (final f in (proto['forbidden'] as List)) {
      basis.add(BasisItem(ref: '13-相牧 F.6 G09', param: '禁忌：$f', grade: Grade.b));
    }
    basis.add(BasisItem(
      ref: '13-相牧 F.6 G09',
      param: '恐惧/创伤史：禁洪水法，仅系统脱敏 + 反条件化',
      value: '命中 G09',
      grade: Grade.b,
    ));
  } else if (hitGates.any((g) => g == 'G06' || g == 'G07' || g == 'G08' || g == 'G10' || g == 'G02' || g == 'G14')) {
    level = VerdictLevel.red;
    headline = '暂不训练：命中福利准入闸，先解决健康/安全问题';
    for (final r in gateReasons) {
      redlines.add(r);
    }
    actions.add(const ActionItem(
      doThis: '先按兽医/专业训犬师意见处理健康或行为风险，再谈训练',
      when: '现在',
      whyRef: '13-相牧 E.1.2 第5条（准入闸/中止闸为硬约束）',
    ));
  } else if (heatHit) {
    level = VerdictLevel.yellow;
    headline = '今天暂停训练：热应激中止闸已触发（气温 > 28°C）';
    actions.add(const ActionItem(
      doThis: '改到清晨/夜晚凉爽时段；今天只做室内自由活动',
      when: '今天',
      whyRef: '13-相牧 XE.W.04',
    ));
    actions.add(ActionItem(
      doThis: '训练上限：每次 ≤${_fmt1(cap)} 分钟 × 每日 ${daily[0]}–${daily[1]} 次（天气允许时）',
      when: '凉爽时段',
      whyRef: '13-相牧 E.13 / F.5.1',
    ));
  } else if (hitGates.contains('G11')) {
    level = VerdictLevel.yellow;
    headline = '新到家/野生：先建立信任与安全边界，不做强制训练';
    for (final r in gateReasons) {
      actions.add(ActionItem(doThis: r, when: '现在', whyRef: '13-相牧 F.6 G11'));
    }
    actions.add(ActionItem(
      doThis: '每次互动 ≤${_fmt1(planned)} 分钟 × 每日 ${daily[0]}–${daily[1]} 次；让它主动靠近，出现躲避/僵住即停止',
      when: '每天',
      whyRef: '13-相牧 E.13 / F.5.1 / F.6 G11',
    ));
  } else if (hitGates.contains('G03')) {
    level = VerdictLevel.yellow;
    headline = '泌乳期：负荷降级，短时多次，以母幼休息为先';
    for (final r in gateReasons) {
      actions.add(ActionItem(doThis: r, when: '每天', whyRef: '13-相牧 F.6 G03'));
    }
    actions.add(ActionItem(
      doThis: '每次训练 ≤${_fmt1(planned)} 分钟 × 每日 ${daily[0]}–${daily[1]} 次；周递增 ≤5%',
      when: '每天',
      whyRef: '13-相牧 F.6 G03 / F.3.5',
    ));
  } else if (hitGates.contains('G01')) {
    level = VerdictLevel.yellow;
    headline = '幼龄期：只做短时低强度互动，不做高冲击/负重训练';
    for (final r in gateReasons) {
      actions.add(ActionItem(doThis: r, when: '每天', whyRef: '13-相牧 F.6 G01'));
    }
    actions.add(ActionItem(
      doThis: '每次训练 ≤${_fmt1(planned)} 分钟 × 每日 ${daily[0]}–${daily[1]} 次，单次别超过上限',
      when: '每天',
      whyRef: '13-相牧 E.13 / F.5.1',
    ));
  } else if (hitGates.contains('G04')) {
    level = VerdictLevel.yellow;
    headline = '短头品种：避开高温时段，短时多次';
    for (final r in gateReasons) {
      actions.add(ActionItem(doThis: r, when: '每天', whyRef: '13-相牧 F.6 G04'));
    }
    actions.add(ActionItem(
      doThis: '每次训练 ≤${_fmt1(planned)} 分钟 × 每日 ${daily[0]}–${daily[1]} 次',
      when: '清晨/傍晚',
      whyRef: '13-相牧 E.13 / F.5.1',
    ));
  } else if (input.fearTraumaHistory) {
    level = VerdictLevel.yellow;
    headline = '有恐惧/创伤史：只用正向强化与系统脱敏，绝不强迫';
    actions.add(const ActionItem(
      doThis: '只用正向强化（零食/夸奖），出现僵住、躲避、拒绝即停止并退一步',
      when: '每次训练',
      whyRef: '13-相牧 F.6 G09',
    ));
    actions.add(ActionItem(
      doThis: '每次训练 ≤${_fmt1(planned)} 分钟 × 每日 ${daily[0]}–${daily[1]} 次；训练前先确认它愿意靠近',
      when: '每天',
      whyRef: '13-相牧 E.13 / F.5.1',
    ));
  } else {
    level = VerdictLevel.green;
    headline = '可以按今天的短课安排练习；每次不超过 ${_fmt1(planned)} 分钟';
    actions.add(ActionItem(
      doThis: '每次训练 ≤${_fmt1(planned)} 分钟 × 每日 ${daily[0]}–${daily[1]} 次，每周 ${weekly[0]}–${weekly[1]} 天',
      when: '每天',
      whyRef: '13-相牧 E.13 / F.5.1',
    ));
    actions.add(ActionItem(
      doThis: '正向强化为主：做对立即奖励；做错不惩罚，拆小步骤重来',
      when: '每次训练',
      whyRef: '13-相牧 阳牧法/阴牧法',
    ));
    actions.add(ActionItem(
      doThis: '训练周期约 ${micro} 天后复评一次：进步了就加一点，退步了就退回上一步',
      when: '第 ${micro} 天',
      whyRef: '13-相牧 F.5.1 T_micro',
    ));
  }

  if (truncated) {
    actions.add(ActionItem(
      doThis: '你想练 ${input.sessionMinutesInput} 分钟，超过上限 ${_fmt1(cap)} 分钟，已按上限截断（单次过长会透支注意力）',
      when: '今天',
      whyRef: '13-相牧 V07 课时长截断',
    ));
  }

  // 行为方案（F.6 / 阳牧法·阴牧法）：fear_water+创伤史 已在上面单独出过，不重复
  final bp = (params['behavior_protocol'] as Map?)?.cast<String, dynamic>();
  final bproto = (bp?[input.behavior] as Map?)?.cast<String, dynamic>();
  if (bproto != null &&
      input.behavior != 'none' &&
      level != VerdictLevel.red &&
      !(input.behavior == 'fear_water' && input.fearTraumaHistory)) {
    final gateTag = (bproto['gate'] as String?) ?? '';
    final protoRef = (bproto['ref'] as String?) ?? '13-相牧 F.6';
    actions.add(ActionItem(
      doThis: '方案：${bproto['protocol']}',
      when: '每次训练',
      whyRef: protoRef,
    ));
    for (final s in (bproto['steps'] as List? ?? const [])) {
      actions.add(ActionItem(doThis: s.toString(), when: '每天', whyRef: protoRef));
    }
    final forb = (bproto['forbidden'] as List? ?? const []).map((e) => e.toString()).toList();
    if (forb.isNotEmpty) {
      actions.add(ActionItem(
        doThis: '禁止：${forb.join('、')}',
        when: '全程',
        whyRef: protoRef,
      ));
      for (final f in forb) {
        basis.add(BasisItem(ref: protoRef, param: '禁忌：$f', grade: Grade.b));
      }
    }
    if (gateTag.isNotEmpty && gateTag != '—') {
      basis.add(BasisItem(ref: protoRef, param: '行为方案对应闸：$gateTag', grade: Grade.b));
    }
  }

  // 学习敏感期（F.7.1）
  final ls = (params['learning_sensitive'] as Map?)?.cast<String, dynamic>();
  final lsi = (ls?[species] as Map?)?.cast<String, dynamic>();
  if (lsi != null) {
    final weeks = input.ageMonths * 52 / 12;
    final s = (lsi['start_weeks'] as num).toDouble();
    final e = (lsi['end_weeks'] as num).toDouble();
    if (weeks >= s && weeks <= e) {
      actions.add(ActionItem(
        doThis: '学习敏感期（约 ${s.round()}–${e.round()} 周龄）：${lsi['task']}；每天少量多次正向接触；${lsi['consequence']}',
        when: '当前窗口期',
        whyRef: (lsi['ref'] as String?) ?? '13-相牧 F.7.1',
      ));
      basis.add(BasisItem(
        ref: (lsi['ref'] as String?) ?? '13-相牧 F.7.1',
        param: '学习敏感期：${lsi['task']}（${s.round()}–${e.round()} 周龄）',
        grade: Grade.b,
      ));
    }
  }

  // 季节负荷（F.7.3）
  if (input.season != 'none' && seasonInfo != null) {
    actions.add(ActionItem(
      doThis: '季节（${seasonInfo['label']}）：${seasonInfo['note']}；本次课时长已按负荷倍率 ${loadMult} 调整',
      when: '当前季节',
      whyRef: (seasonInfo['ref'] as String?) ?? '13-相牧 F.7.3',
    ));
    basis.add(BasisItem(
      ref: (seasonInfo['ref'] as String?) ?? '13-相牧 F.7.3',
      param: '季节负荷倍率（${seasonInfo['label']}）= $loadMult',
      grade: Grade.c,
    ));
  }

  // 负荷规则（F.3.5–F.3.8）：仅在允许训练时给出
  final lr = (params['load_rules'] as Map?)?.cast<String, dynamic>();
  if (lr != null && level != VerdictLevel.red) {
    final inc = lr['weekly_progression_pct_max'] ?? 10;
    final incLow = lr['weekly_progression_pct_max_rehab_or_juvenile'] ?? 5;
    final rehab = input.postSurgery || input.ageMonths < 12 || hitGates.contains('G03');
    final deload = (lr['deload_interval_weeks'] as List? ?? const [3, 4]).join('–');
    final trials = (lr['effective_trials_per_session'] as List? ?? const [10, 60]).join('–');
    final prRate = (lr['positive_reinforcement_per_min'] as List? ?? const [1, 4]).join('–');
    final rest = (lr['rest_between_sets_sec'] as List? ?? const [30, 300]).join('–');
    final food = (lr['training_food_pct_daily_max'] as List? ?? const [10, 15]).join('–');
    final gap = (lr['training_feeding_gap_hours'] as Map?)?.cast<String, dynamic>() ?? const {};
    final cadence = (lr['review_cadence_days'] as List? ?? const [1, 7, 30, 90]).join(' / ');
    final tMacro = (lr['T_macro_multiplier'] as num?)?.toInt() ?? 6;
    actions.add(ActionItem(
      doThis: '训练负荷：周递增 ≤${rehab ? incLow : inc}%${rehab ? '（康复/幼龄/泌乳）' : ''}；每 $deload 周设减载周；训练:恢复 ${lr['work_recovery_ratio']}',
      when: '每周计划',
      whyRef: '13-相牧 F.3.5 / F.3.8',
    ));
    actions.add(ActionItem(
      doThis: '单次课：有效试次 $trials；正强化 $prRate 次/分钟；标记延迟 ≤${lr['marker_delay_sec_max']} 秒；组间休息 $rest 秒',
      when: '每次训练',
      whyRef: '13-相牧 F.3.6 / F.3.7',
    ));
    actions.add(ActionItem(
      doThis: '训练用食物 ≤ 日粮 $food%；训练前 ${gap['before']} 小时、训练后 ${gap['after']} 小时不喂正餐；厌恶刺激默认 ${lr['aversive_stimulus_default']}；${lr['deprivation_cap']}',
      when: '每次训练',
      whyRef: '13-相牧 F.3.6 / XE.R.07',
    ));
    actions.add(ActionItem(
      doThis: '复评节律：第 $cadence 日；阶段复评 T_macro = $tMacro × T_micro（约 ${micro * tMacro} 天）',
      when: '复评日',
      whyRef: '13-相牧 F.3.5 / E.13',
    ));
    basis.add(BasisItem(
      ref: '13-相牧 F.3.5–F.3.8',
      param: '负荷规则：周递增 ≤$inc%（康复/幼龄 ≤$incLow%）、减载周、训练:恢复 ${lr['work_recovery_ratio']}、厌恶刺激默认 ${lr['aversive_stimulus_default']}',
      grade: Grade.b,
    ));
  }

  // 用途权重（F.7.4）
  final pw = (params['purpose_weights'] as Map?)?.cast<String, dynamic>();
  final pwi = (pw?[input.purpose] as Map?)?.cast<String, dynamic>();
  if (pwi != null) {
    final w = (pwi['w'] as Map).cast<String, dynamic>();
    final wTxt = ['M', 'X', 'Y', 'Z'].map((k) => '$k ${w[k]}').join(' / ');
    basis.add(BasisItem(
      ref: (pwi['ref'] as String?) ?? '13-相牧 F.7.4',
      param: '用途权重（${pwi['label']}）：$wTxt',
      grade: Grade.c,
    ));
  }

  // 中止闸（W01–W09）常驻提醒
  final w01 = (stopGates['W01'] as Map?)?['threshold_x_baseline'] ?? 2;
  final w02 = (stopGates['W02'] as Map?)?['threshold_pct_baseline'] ?? 150;
  final w06 = (stopGates['W06'] as Map?)?['threshold'] ?? 2;
  final w08 = ((stopGates['W08'] as Map?)?['days'] as List?) ?? const [3, 7];
  final w08d = (stopGates['W08'] as Map?)?['default_days'] ?? 5;
  actions.add(ActionItem(
    doThis: '中止闸（W01–W09）：应激超基线 ${w01}×、心率恢复 >${w02}% 基线、跛行/疼痛 ≥2、正确率连续 3 课下降 ≥15%、拒训/拒食 ${w06} 次、刻板/自残（零容忍）→ 立即停止；休整 ${w08[0]}–${w08[1]} 天（默认 $w08d 天）后经兽医/福利/降级复核再准入（W08/W09）',
    when: '每次训练',
    whyRef: '13-相牧 F.3.8 W01–W09',
  ));

  // 依据
  basis.add(BasisItem(
    ref: '13-相牧 F.5.1 / E.13.2',
    param: '${c['name']}（${c['z']}）：W_ref=$wRef kg，体能 ${lPhysRef.round()} min／注意 ${lAttRef.round()} min，L_max=${lMax.round()}（ψ=${c['psi']}）',
    value: '本次上限 ${_fmt1(planned)} min（注意受限）',
    grade: grade,
  ));
  basis.add(BasisItem(
    ref: '13-相牧 E.13.3',
    param: 'L_phys = $lPhysRef × (${input.weightKg} / $wRef)^0.25 = ${_fmt1(lPhys)}；L_att = $lAttRef × ${c['psi']}${isSenior ? ' × $seniorFactor' : ''} = ${_fmt1(lAtt)}；取小 ${_fmt1(cap)}',
    value: '正确锚定 $wRef kg（不是 500 kg 马锚）',
    grade: Grade.b,
  ));
  if (isSenior) {
    basis.add(BasisItem(
      ref: '13-相牧 F.7.1',
      param: '${params['senior_note'] ?? '老龄期：L_att 下调'}（≥$seniorMonths 月龄，×$seniorFactor）',
      value: 'L_att ${_fmt1(baseLAtt)} → ${_fmt1(lAtt)}',
      grade: Grade.b,
    ));
  }
  basis.add(BasisItem(
    ref: '13-相牧 XE.W.04',
    param: '犬猫热应激阈：heat_metric=T_a，>28°C（不套用牛 THI 78）',
    grade: Grade.b,
  ));
  if (hitGates.isNotEmpty) {
    for (final h in hitGates) {
      if (h == 'W04') continue;
      final g = gateList.firstWhere((e) => e['code'] == h, orElse: () => {});
      if (g.isNotEmpty) {
        basis.add(BasisItem(
          ref: (g['ref'] as String?) ?? '13-相牧 F.6',
          param: '${g['code']} ${g['name']}',
          value: g['action']?.toString(),
          grade: Grade.b,
        ));
      }
    }
  }
  basis.add(const BasisItem(
    ref: '13-相牧 E.1.2 第5条',
    param: '福利前置：准入闸与中止闸为硬约束，优先级高于任何训练目标',
    grade: Grade.b,
  ));

  final prov = <String, String>{
    'species': 'observed',
    'weight_kg': 'observed',
    'age_months': 'observed',
    'behavior': 'observed',
    'fear_trauma_history': input.fearTraumaHistory ? 'observed' : 'default',
    'brachycephalic': input.brachycephalic ? 'observed' : 'default',
    'heart_lung_disease': input.heartLungDisease ? 'observed' : 'default',
    'orthopedic_problem': input.orthopedicProblem ? 'observed' : 'default',
    'post_surgery': input.postSurgery ? 'observed' : 'default',
    'aggression': input.aggression ? 'observed' : 'default',
    'pregnant': input.pregnant ? 'observed' : 'default',
    if (input.todayTempC == null) 'today_temp_c': 'default',
    if (input.sessionMinutesInput == null) 'session_minutes_input': 'default',
    if (input.purpose != 'companion') 'purpose': 'observed',
    if (input.season != 'none') 'season': 'observed',
    if (input.lactating) 'lactating': 'observed',
    if (input.wildOrNew) 'wild_or_new': 'observed',
    if (input.onMedication) 'on_medication': 'observed',
  };

  final inputJson = input.toJson();
  final inputHash = hashOf({'input': inputJson, 'param': paramVersion});
  final payloadNoHash = {
    'meta': {
      'ts': ts,
      'module': 'XM',
      'kernel_version': kKernelVersion,
      'param_pack_version': paramVersion,
      'schema_version': kSchemaVersion,
    },
    'verdict': {
      'level': verdictName(level),
      'headline': headline,
      'redlines': redlines,
    },
    'actions': actions.map((a) => a.toJson()).toList(),
    'basis': basis.map((b) => b.toJson()).toList(),
    'provenance': prov,
    'input_hash': inputHash,
  };
  final payloadHash = hashOf(payloadNoHash);

  return XmResult(
    payload: CardPayload(
      module: 'XM',
      cardId: 'XM-${inputHash.substring(0, 10)}',
      ts: ts,
      level: level,
      headline: headline,
      redlines: redlines,
      gates: {for (final h in hitGates) h: 'hit'},
      actions: actions,
      basis: basis,
      provenance: Provenance(prov),
      kernelVersion: kKernelVersion,
      paramVersion: paramVersion,
      schemaVersion: kSchemaVersion,
      inputHash: inputHash,
      payloadHash: payloadHash,
    ),
    sessionMinutes: planned,
    lPhys: lPhys,
    lAtt: lAtt,
    gateSubset: hitGates.join(','),
    hitGates: hitGates,
  );
}

String _fmt1(double v) {
  final s = v.toStringAsFixed(1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}
