// 复查提醒：从卡面 + 输入 + 参数包推出「建议复查日期」。
// 纯函数，无 IO / 无时钟（now 由调用方传入）。
//
// 口径全部来自原文（不发明数字）：
//   XM 13-相牧 F.5.1 / E.13：T_micro_days（犬 21 日、猫 14 日）→ 训练周期复评
//   DT 12-饲疗 E.1.4：COMP 域饲疗单默认有效期 30 d
//   PT 08-药疗 A.5.1：复评节点 t_k ∈ {0.5,1,2,4}×τ治，τ治≈3 日 → 首节点 0.5×3=1.5 日
// 红卡 / 灰卡不设复查提醒（红卡是立刻就医/停用，灰卡不可信不显示）。

import 'dart:convert';

import 'models.dart';

class RecheckInfo {
  final int dueAtMs; // 建议复查时间（毫秒）
  final double days; // 间隔天数
  final String ref; // 原文依据
  final String note; // 人话说明
  const RecheckInfo({required this.dueAtMs, required this.days, required this.ref, required this.note});
}

enum RecheckStatus { overdue, dueSoon, upcoming }

RecheckStatus recheckStatus(RecheckInfo info, int nowMs) {
  if (nowMs >= info.dueAtMs) return RecheckStatus.overdue;
  if (info.dueAtMs - nowMs <= 3 * 86400000) return RecheckStatus.dueSoon;
  return RecheckStatus.upcoming;
}

String _fmtDays(double d) => d == d.roundToDouble() ? '${d.round()}' : d.toStringAsFixed(1);

/// 按卡面 + 输入 + 三册参数包推复查节点；不适用（红/灰卡、未知模块）返回 null。
RecheckInfo? recheckFor(
  CardPayload p,
  Map<String, dynamic> input, {
  Map<String, dynamic>? dt,
  Map<String, dynamic>? pt,
  Map<String, dynamic>? xm,
}) {
  if (p.level == VerdictLevel.red || p.level == VerdictLevel.gray) return null;

  if (p.module == 'XM') {
    final species = (input['species'] as String?) ?? 'dog';
    final clusters = (xm?['clusters'] as Map?)?.cast<String, dynamic>();
    final c = (clusters?[species] as Map?)?.cast<String, dynamic>();
    final days = (c?['T_micro_days'] as num?)?.toDouble();
    if (days == null || days <= 0) return null;
    return RecheckInfo(
      dueAtMs: p.ts + (days * 86400000).round(),
      days: days,
      ref: '13-相牧 F.5.1 / E.13 T_micro（犬 21 日、猫 14 日）',
      note: '训练周期约 ${_fmtDays(days)} 天后复评一次：进步了加一点，退步退回上一步',
    );
  }

  if (p.module == 'DT') {
    final rc = (dt?['recheck'] as Map?)?.cast<String, dynamic>();
    final by = (rc?['by_level'] as Map?)?.cast<String, dynamic>();
    final days = (by?[verdictName(p.level)] as num?)?.toDouble();
    if (days == null || days <= 0) return null;
    return RecheckInfo(
      dueAtMs: p.ts + (days * 86400000).round(),
      days: days,
      ref: '12-饲疗 E.1.4 有效期（COMP 域默认 30 d）',
      note: '饲疗单有效期 ${_fmtDays(days)} 天：到期或主证变更、BCS 跨档时复评',
    );
  }

  if (p.module == 'PT') {
    final rc = (pt?['recheck'] as Map?)?.cast<String, dynamic>();
    final by = (rc?['by_level'] as Map?)?.cast<String, dynamic>();
    final days = (by?[verdictName(p.level)] as num?)?.toDouble();
    if (days == null || days <= 0) return null;
    return RecheckInfo(
      dueAtMs: p.ts + (days * 86400000).round(),
      days: days,
      ref: '08-药疗 A.5.1 复评节点 0.5×τ治（τ治≈3 日）',
      note: '慎用/严格限制：约 ${_fmtDays(days)} 日后复评（0.5×τ治），有不适提前就医',
    );
  }

  return null;
}

/// 复查日期文本（YYYY-MM-DD）
String fmtRecheckDate(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String p2(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${p2(d.month)}-${p2(d.day)}';
}

/// 状态文案：已到复查 / N 天后复查
String recheckStatusText(RecheckInfo info, int nowMs) {
  final diff = info.dueAtMs - nowMs;
  if (diff <= 0) {
    final over = (-diff) / 86400000;
    return over < 1 ? '今天该复查' : '已到复查（超 ${over.ceil()} 天）';
  }
  if (diff < 86400000) return '今天该复查';
  final d = (diff / 86400000).ceil();
  return '$d 天后复查';
}

// ── 上次同药结论（药表单用）──────────────────────────────────

/// 药名归一（与药疗内核 _matchContra 一致）：去空格、去全角括号内容、小写。
String normDrugName(String s) {
  var t = s.trim().toLowerCase();
  t = t.replaceAll(RegExp(r'[（(].*?[）)]'), '');
  t = t.replaceAll(RegExp(r'\s+'), '');
  return t;
}

/// 在账本行里找「同一只宠物 + 同一个药名」的最近一张 PT 卡。
/// [petId] 为 null 时只匹配未关联宠物的卡（避免串宠物）。rows 需按 ts 倒序。
Map<String, dynamic>? findLastSameDrug(
  List<Map<String, dynamic>> rows, {
  int? petId,
  required String drugName,
}) {
  final nd = normDrugName(drugName);
  if (nd.isEmpty || nd == '（未填）') return null;
  for (final r in rows) {
    if (r['module'] != 'PT') continue;
    final rid = (r['pet_id'] as num?)?.toInt();
    if (rid != petId) continue;
    Map<String, dynamic> inp;
    try {
      final raw = r['input_json'];
      final decoded = raw is String ? jsonDecode(raw) : raw;
      inp = ((decoded as Map?) ?? const {}).cast<String, dynamic>();
    } catch (_) {
      continue;
    }
    final dn = normDrugName((inp['drug_name'] as String?) ?? '');
    if (dn.isEmpty) continue;
    if (dn == nd || dn.contains(nd) || nd.contains(dn)) return r;
  }
  return null;
}
