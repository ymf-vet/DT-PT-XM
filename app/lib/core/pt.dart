// 药疗内核 PT · UPS（公众链路）
// 原文：08-药疗 A.6.5（合规门）/ B.5（折算系数，内部校验用）/ B.7.3（禁忌总表）/ A.9 示例2
// 纯函数：无 IO / 无时钟 / 无随机。
// B2 红线先行；B3 公众端永久不出剂量（任何形式）。

import 'dart:math' as math;

import 'dose_guard.dart';
import 'hash.dart';
import 'models.dart';

double kPow(double x, double e) => math.pow(x, e).toDouble();

class PtInput {
  final String species; // dog | cat
  final double weightKg;
  final String drugName;
  final String situation; // ingestion | someone_feeding | want_to_ask
  final int? ageMonths;
  final bool mdr1Defect; // 犬 MDR1 缺陷品系（F02）
  final bool pregnant;
  final bool kidneyDisease;
  final bool liverDisease;

  const PtInput({
    required this.species,
    required this.weightKg,
    required this.drugName,
    this.situation = 'want_to_ask',
    this.ageMonths,
    this.mdr1Defect = false,
    this.pregnant = false,
    this.kidneyDisease = false,
    this.liverDisease = false,
  });

  Map<String, dynamic> toJson() => {
        'species': species,
        'weight_kg': weightKg,
        'drug_name': drugName,
        'situation': situation,
        if (ageMonths != null) 'age_months': ageMonths,
        'mdr1_defect': mdr1Defect,
        'pregnant': pregnant,
        'kidney_disease': kidneyDisease,
        'liver_disease': liverDisease,
      };
}

class PtGateResult {
  final String overall; // APPROVABLE | BLOCKED
  final Map<String, String> gates; // G0..G6 → pass | fail | n/a
  final List<String> hits; // 命中的禁忌位与说明
  final String? level; // X | W | Q | null
  final String? drugCanonical;
  final String? mechanism;
  final String? ref;
  final List<String> flags; // 命中的 F 标志位（F01/F02/...）
  final String? firstAid; // 命中条目的误食急救文案（无剂量）

  const PtGateResult({
    required this.overall,
    required this.gates,
    required this.hits,
    this.level,
    this.drugCanonical,
    this.mechanism,
    this.ref,
    this.flags = const [],
    this.firstAid,
  });
}

/// 药名归一：去空格、去全角括号内容、小写
String _normDrug(String s) {
  var t = s.trim().toLowerCase();
  t = t.replaceAll(RegExp(r'[（(].*?[）)]'), '');
  t = t.replaceAll(RegExp(r'\s+'), '');
  return t;
}

/// 匹配禁忌表：收集全部命中的 hit（含 condition 判定），按严重度取最高（X > W > Q）
Map<String, dynamic>? _matchContra(String drug, String species, PtInput input, Map<String, dynamic> params) {
  final list = (params['contraindications'] as List).cast<Map>();
  final nd = _normDrug(drug);
  final found = <Map<String, dynamic>>[];
  for (final entry in list) {
    final names = <String>[entry['drug'] as String];
    final aliases = (entry['aliases'] as List?)?.map((e) => e.toString()) ?? const <String>[];
    names.addAll(aliases);
    final matched = names.any((n) {
      final nn = _normDrug(n);
      return nd == nn || nd.contains(nn) || nn.contains(nd) && nd.length >= 2;
    });
    if (!matched) continue;
    for (final h in (entry['hits'] as List).cast<Map>()) {
      final sp = (h['species'] as List).map((e) => e.toString()).toList();
      if (!sp.contains(species)) continue;
      final cond = h['condition'] as String?;
      if (cond != null) {
        // 支持 age_months_lt:8 / mdr1 / pregnant
        final m = RegExp(r'^age_months_lt:(\d+)$').firstMatch(cond);
        if (m != null) {
          final lim = int.parse(m.group(1)!);
          if (input.ageMonths == null || input.ageMonths! >= lim) continue;
        } else if (cond == 'mdr1') {
          if (!input.mdr1Defect) continue;
        } else if (cond == 'pregnant') {
          if (!input.pregnant) continue;
        } else {
          continue;
        }
      }
      final flagStr = (h['flag'] ?? '').toString();
      found.add({
        'drug': entry['drug'],
        'level': h['level'],
        'flag': flagStr,
        'flags': flagStr.split(RegExp(r'[,，/、\s]+')).where((e) => e.isNotEmpty).toList(),
        'mechanism': h['mechanism'] ?? '',
        'public': h['public'] ?? '',
        'ref': h['ref'] ?? '',
        'first_aid': h['first_aid'] ?? '',
      });
    }
  }
  if (found.isEmpty) return null;
  int rank(dynamic lv) => lv == 'X' ? 3 : (lv == 'W' ? 2 : 1);
  found.sort((a, b) => rank(b['level']).compareTo(rank(a['level'])));
  return found.first;
}

// ── B.5.1 折算系数（内部校验用；不上公众卡）────────────────────────────
/// rho = (W/500)^0.75 * k_met * k_gut；按公式重算值（B.5.1）
double rhoFormula(double weightKg, double kMet, double kGut) {
  final w = weightKg / 500.0;
  return kPow(w, 0.75) * kMet * kGut;
}


/// 猫 UGT 绝对禁忌判定用 κ_path = 0.10；剂量上界折减用 0.29（原文 B.7.2）
const double kCatUgTPercentPath = 0.10;

/// 合规门（A.6.5）——公众链路只算 G0/G1/G2（G3 剂量链不出公众端；G4–G6 视情况）
PtGateResult ptGates(PtInput input, Map<String, dynamic> params) {
  final species = input.species;
  final zc = (params['z_clusters'] as Map).cast<String, dynamic>();
  final cluster = (zc[species] as Map?)?.cast<String, dynamic>();
  final gates = <String, String>{
    'G0': 'pass',
    'G1': 'n/a', // 法规禁用清单不在公众端存实体（B.7.4：UPPC 只存结构不存清单）
    'G2': 'pass',
    'G3': 'n/a', // 公众端不出剂量，G3 不运行
    'G4': 'pass',
    'G5': 'n/a',
    'G6': 'n/a',
  };

  // G0 身份：物种已收录（犬 Z1.6 / 猫 Z1.7 已登记）+ 体重在簇登记范围内（狗 1.5–90 kg）
  if (cluster == null) {
    gates['G0'] = 'fail';
  } else if (species == 'dog') {
    if (input.weightKg < 1.5 || input.weightKg > 90) gates['G0'] = 'fail';
  } else if (species == 'cat') {
    if (input.weightKg < 0.5 || input.weightKg > 15) gates['G0'] = 'fail';
  }

  // G2 种属禁忌：禁忌表 + 猫 UGT 底物安全系数 + 猫严格限制清单
  final hit = _matchContra(input.drugName, species, input, params);
  final hits = <String>[];
  String? level;
  String? canonical;
  String? mechanism;
  String? ref;
  var flags = <String>[];
  String? firstAid;

  if (hit != null) {
    level = hit['level'] as String?;
    canonical = hit['drug'] as String?;
    // B3：卡面绝不出现剂量 → public 优先，其次把 mechanism 脱敏
    mechanism = publicDoseText(hit['public'] as String?, hit['mechanism'] as String?);
    ref = hit['ref'] as String?;
    flags = ((hit['flags'] as List?) ?? const []).map((e) => e.toString()).toList();
    final fa = (hit['first_aid'] as String? ?? '').trim();
    if (fa.isNotEmpty) firstAid = fa;
    hits.add('$canonical：${hit['level'] == 'X' ? '绝对禁忌' : (hit['level'] == 'W' ? '慎用/严格限制' : '待核')}'
        '${(hit['flag'] as String).isNotEmpty ? '（${hit['flag']}）' : ''}');
    if (level == 'X') {
      gates['G2'] = 'fail';
    } else if (level == 'W') {
      gates['G2'] = 'warn';
    }
  }

  // 猫严格限制清单（美洛昔康等，原文 B.7.3）
  if (species == 'cat') {
    final strict = (params['cat_strict_limits'] as Map).cast<String, dynamic>();
    final nd = _normDrug(input.drugName);
    for (final k in strict.keys) {
      final nk = _normDrug(k);
      if (nd == nk || nd.contains(nk)) {
        if (canonical == null) {
          canonical = k;
          level = 'W';
          // B3：卡面绝不出现剂量 → public 优先，其次把 limit 脱敏
          mechanism = publicDoseText(
              (strict[k] as Map)['public'] as String?,
              (strict[k] as Map)['limit'] as String?);
          ref = (strict[k] as Map)['ref'] as String?;
        }
        hits.add('$k：猫严格限制（${gates['G2'] == 'fail' ? '同时见上条禁忌' : '须兽医确认并监测'}）');
        if (gates['G2'] == 'pass') gates['G2'] = 'warn';
      }
    }
  }

  // 孕畜（B.8.2 妊娠动物：活血破瘀、峻下、子宫收缩类禁忌）→ 直接提示兽医
  if (input.pregnant) {
    hits.add('妊娠动物：活血破瘀/峻下/子宫收缩类禁用或慎用，需兽医确认');
    if (gates['G2'] == 'pass') gates['G2'] = 'warn';
  }

  final overall = (gates['G1'] == 'fail' || gates['G2'] == 'fail' || gates['G0'] == 'fail')
      ? 'BLOCKED'
      : 'APPROVABLE';

  return PtGateResult(
    overall: overall,
    gates: gates,
    hits: hits,
    level: level,
    drugCanonical: canonical,
    mechanism: mechanism,
    ref: ref,
    flags: flags,
    firstAid: firstAid,
  );
}

CardPayload ptCompute(PtInput input, Map<String, dynamic> params, {int ts = 0}) {
  final paramVersion = params['version'] as String? ?? 'pt-unknown';
  final g = ptGates(input, params);
  final species = input.species;
  final isCat = species == 'cat';

  final redlines = <String>[];
  final actions = <ActionItem>[];
  final basis = <BasisItem>[];

  VerdictLevel level;
  String headline;

  if (g.gates['G0'] == 'fail') {
    level = VerdictLevel.gray;
    headline = '无法判断：物种未收录或体重超出登记范围，这个输入本程序不处理';
    actions.add(const ActionItem(doThis: '请确认物种是犬或猫，并重新填写体重'));
  } else if (g.overall == 'BLOCKED') {
    level = VerdictLevel.red;
    headline = isCat
        ? '禁止使用：这在猫是绝对禁忌，可能导致严重中毒甚至死亡'
        : '禁止使用：这在犬是绝对禁忌，可能造成严重伤害';
    if (input.situation == 'ingestion') {
      redlines.add('如果已经误食：立即带上药名/包装去最近的宠物医院，不要自行催吐');
      actions.add(const ActionItem(
        doThis: '马上带去宠物医院，带上药名或包装；不要在家自行催吐',
        when: '立刻',
        whyRef: '08-药疗 A.9 示例2（G2 拦截）',
      ));
    } else {
      redlines.add('立刻停用/不要喂；已喂入的立即就医');
      actions.add(const ActionItem(
        doThis: '立即停用并联系兽医；不要自行换药',
        when: '立刻',
        whyRef: '08-药疗 A.9 示例2（G2 拦截）',
      ));
    }
    basis.add(BasisItem(
      ref: g.ref ?? '08-药疗 B.7.3',
      param: '${g.drugCanonical ?? input.drugName}：${g.mechanism ?? '绝对禁忌'}',
      value: (g.hits.isNotEmpty ? g.hits.first : null),
      grade: Grade.b,
    ));
  } else if (g.gates['G2'] == 'warn') {
    level = VerdictLevel.yellow;
    headline = '慎用/需兽医确认：有明确的限制条件，不要自行决定用量与疗程';
    actions.add(const ActionItem(
      doThis: '先联系兽医确认是否适用、是否需要监测；不要自行加量或长期喂',
      when: '用药前',
      whyRef: '08-药疗 B.7.3（⚠ 慎用或严格限制）',
    ));
    if (input.situation == 'ingestion') {
      redlines.add('误食已发生：如有明显不适（呕吐/精神差/抽搐）立即就医');
    }
    if (isCat && input.kidneyDisease) {
      redlines.add('猫有慢性肾病：美洛昔康等部分药物在猫慢性肾病禁用，须兽医明确同意');
    }
    basis.add(BasisItem(
      ref: g.ref ?? '08-药疗 B.7.3',
      param: '${g.drugCanonical ?? input.drugName}：${g.hits.isNotEmpty ? g.hits.first : '慎用/严格限制'}',
      value: g.mechanism,
      grade: Grade.b,
    ));
  } else {
    level = VerdictLevel.green;
    headline = '未见犬猫禁忌记载，但请遵医嘱：本程序只查禁忌，不做诊断也不出用量';
    actions.add(const ActionItem(
      doThis: '按兽医医嘱或药品标签使用；不要自行增减剂量或延长疗程',
      when: '用药时',
      whyRef: '08-药疗 A.6.5（G0–G6）；卷宗 §1.4 第1条',
    ));
    if (input.situation == 'ingestion') {
      actions.add(const ActionItem(
        doThis: '已误食：观察 24–48 小时精神状态、呕吐、排便；有异常立即就医',
        when: '误食后当天起',
        whyRef: '08-药疗 A.4 监测',
      ));
    }
    basis.add(const BasisItem(
      ref: '08-药疗 B.7.3',
      param: '禁忌表未命中（仅表示"表内未收录该组合"，不等于安全）',
      grade: Grade.c,
    ));
  }

  // ── 上下文补充：年龄阶段 / 器官状态 / 误食急救 / 标志位释义（全部无剂量）──
  if (g.gates['G0'] != 'fail') {
    final ageStages = (params['age_stages'] as Map?)?.cast<String, dynamic>();
    String? ageKey;
    if (input.ageMonths != null) {
      final am = input.ageMonths!;
      if (am < 4) {
        ageKey = 'infant';
      } else if (am < 8) {
        ageKey = 'juvenile';
      } else if (am < 108) {
        ageKey = 'adult';
      } else {
        ageKey = 'senior';
      }
    }
    final ageInfo = (ageStages?[ageKey] as Map?)?.cast<String, dynamic>();
    if (ageInfo != null && ageKey != 'adult') {
      actions.add(ActionItem(
        doThis: '${ageInfo['label']}：${ageInfo['note']}',
        when: '用药前',
        whyRef: (ageInfo['ref'] as String?) ?? '08-药疗 B.8.1',
      ));
      basis.add(BasisItem(
        ref: (ageInfo['ref'] as String?) ?? '08-药疗 B.8.1',
        param: '年龄阶段：${ageInfo['label']}',
        value: (ageKey == 'senior' || ageKey == 'infant') ? '剂量上限需收紧（公众端不显示剂量）' : null,
        grade: Grade.b,
      ));
    }

    final organ = (params['organ_notes'] as Map?)?.cast<String, dynamic>();
    if (organ != null) {
      if (input.liverDisease) {
        actions.add(ActionItem(
          doThis: '${organ['liver']}',
          when: '用药前',
          whyRef: '08-药疗 B.8.1 / 1.1.5',
        ));
        basis.add(BasisItem(ref: '08-药疗 B.8.1', param: '肝病状态：${organ['liver']}', grade: Grade.b));
      }
      if (input.kidneyDisease) {
        final k = organ[isCat ? 'kidney_cat' : 'kidney_dog'] ?? organ['kidney_dog'];
        if (k != null) {
          actions.add(ActionItem(doThis: '$k', when: '用药前', whyRef: '08-药疗 B.8.1 / B.7.3'));
          basis.add(BasisItem(ref: '08-药疗 B.8.1', param: '肾病状态：$k', grade: Grade.b));
        }
      }
      if (input.pregnant) {
        final pn = organ['pregnant'];
        if (pn != null) {
          actions.add(ActionItem(doThis: '$pn', when: '用药前', whyRef: '08-药疗 B.8.2'));
        }
      }
    }

    // 误食 / 他人在喂：给急救与核对步骤（来源 A.4 与知识库）
    final fa = (params['ingestion_first_aid'] as Map?)?.cast<String, dynamic>();
    if (fa != null && (input.situation == 'ingestion' || input.situation == 'someone_feeding')) {
      final key = input.situation == 'ingestion' ? 'general' : 'someone_feeding';
      final steps = (fa[key] as List?)?.map((e) => e.toString()).toList() ?? const <String>[];
      if (steps.isNotEmpty) {
        actions.add(ActionItem(
          doThis: '${input.situation == 'ingestion' ? '误食处理' : '他人在喂'}：${steps.map((s) => '· $s').join(' ')}',
          when: input.situation == 'ingestion' ? '立刻' : '现在',
          whyRef: (fa['ref'] as String?) ?? '08-药疗 A.4',
        ));
      }
    }
    if (g.firstAid != null && (input.situation == 'ingestion' || input.situation == 'someone_feeding')) {
      actions.add(ActionItem(
        doThis: g.firstAid!,
        when: input.situation == 'ingestion' ? '立刻' : '现在',
        whyRef: g.ref ?? '08-药疗 B.7.3',
      ));
    }

    // 标志位释义（F 位）
    final gloss = (params['flag_glossary'] as Map?)?.cast<String, dynamic>();
    if (gloss != null) {
      for (final f in g.flags) {
        final meaning = gloss[f];
        if (meaning == null) continue;
        basis.add(BasisItem(
          ref: '08-药疗 附录J.5.3 / B.7.3',
          param: '$f $meaning',
          grade: Grade.b,
        ));
      }
    }
  }

  // 公众端永久带的一句（与置信级无关）
  const disclaimer = '本卡不构成执业兽医处方：判断权在执业兽医；任何用药决定请由兽医作出。';

  final prov = <String, String>{
    'species': 'observed',
    'weight_kg': 'observed',
    'drug_name': 'observed',
    'situation': 'observed',
    if (input.ageMonths == null) 'age_months': 'default',
    'age_stage': input.ageMonths == null ? 'default' : 'observed',
    'mdr1_defect': input.mdr1Defect ? 'observed' : 'default',
    'pregnant': input.pregnant ? 'observed' : 'default',
    'kidney_disease': input.kidneyDisease ? 'observed' : 'default',
    'liver_disease': input.liverDisease ? 'observed' : 'default',
  };

  final inputJson = input.toJson();
  final inputHash = hashOf({'input': inputJson, 'param': paramVersion});
  final payloadNoHash = {
    'meta': {
      'ts': ts,
      'module': 'PT',
      'kernel_version': kKernelVersion,
      'param_pack_version': paramVersion,
      'schema_version': kSchemaVersion,
    },
    'verdict': {
      'level': verdictName(level),
      'headline': headline,
      'redlines': redlines,
      'gates': g.gates,
    },
    'actions': actions.map((a) => a.toJson()).toList(),
    'basis': basis.map((b) => b.toJson()).toList(),
    'provenance': prov,
    'disclaimer': disclaimer,
    'input_hash': inputHash,
  };
  final payloadHash = hashOf(payloadNoHash);

  return CardPayload(
    module: 'PT',
    cardId: 'PT-${inputHash.substring(0, 10)}',
    ts: ts,
    level: level,
    headline: headline,
    redlines: redlines,
    gates: g.gates,
    actions: actions,
    basis: basis,
    provenance: Provenance(prov),
    kernelVersion: kKernelVersion,
    paramVersion: paramVersion,
    schemaVersion: kSchemaVersion,
    inputHash: inputHash,
    payloadHash: payloadHash,
  );
}

/// 供 golden 内部校验：返回 [rho, kappa_safe_kind]
double ptRho(double weightKg, String species) {
  if (species == 'dog') return rhoFormula(weightKg, 1.3, 1.0);
  return rhoFormula(weightKg, 1.5, 0.7);
}
