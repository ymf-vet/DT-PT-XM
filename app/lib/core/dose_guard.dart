// 剂量文本守门（B3 落地的内核侧工具）：纯函数，无 IO。
//
// 红线：药疗公众端永久不出剂量（任何形式）。
// 参数包里有些字段（strict limit / 中药 mechanism）原本是给专业端写的，带剂量；
// 内核把它们写进卡面之前必须先过这里：
//   1) 优先用参数里的 public 文案（人话、无剂量）；
//   2) 没有 public 就用 redactDoseText 把含剂量的分句整句删掉；
//   3) 删完为空 → 给一句固定兜底（"具体用量请遵兽医"），绝不把剂量原文露出去。

/// 剂量文本模式（mg / μg / ug / ml / g 数值、mg/kg、毫克、微克）
final RegExp kDoseTextPattern =
    RegExp(r'(\b\d+(\.\d+)?\s*(mg|μg|ug|ml|g)\b)|mg/kg|毫克|微克', caseSensitive: false);

bool hasDoseText(String text) => kDoseTextPattern.hasMatch(text);

/// 固定兜底：没有任何可公开文案时用（不带任何数字）
const String kDoseFallbackPublic = '具体用量与疗程请遵兽医（本程序不显示剂量）';

/// 把文本按分句切开，丢掉含剂量的分句；全丢光则返回 [fallback]。
String redactDoseText(String? text, {String fallback = kDoseFallbackPublic}) {
  final t = (text ?? '').trim();
  if (t.isEmpty) return fallback;
  if (!hasDoseText(t)) return t;
  // 分句：；;。，, 换行（保留分句之间的中文标点风格）
  final parts = t.split(RegExp(r'[；;。\n]+'));
  final kept = <String>[];
  for (final raw in parts) {
    final seg = raw.trim();
    if (seg.isEmpty) continue;
    if (hasDoseText(seg)) {
      // 分句里可能还有不带剂量的半句（用逗号隔开）：再按逗号切一层
      final subs = seg.split(RegExp(r'[，,]+'));
      final keptSubs = subs.map((e) => e.trim()).where((e) => e.isNotEmpty && !hasDoseText(e)).toList();
      if (keptSubs.isNotEmpty) kept.add(keptSubs.join('，'));
    } else {
      kept.add(seg);
    }
  }
  if (kept.isEmpty) return fallback;
  return kept.join('；');
}

/// 卡面文本取值：public 优先，其次脱敏，最后兜底。
String publicDoseText(String? publicText, String? internalText, {String fallback = kDoseFallbackPublic}) {
  final p = (publicText ?? '').trim();
  if (p.isNotEmpty && !hasDoseText(p)) return p;
  return redactDoseText(internalText, fallback: fallback);
}
