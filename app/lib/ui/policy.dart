// 显示策略（B3 的落地面）：四色 + 置信规则 + 剂量永不显示断言。
// 纯函数，可单测。

import '../core/models.dart';

class VerdictStyle {
  final String label;
  final String subtitle;
  const VerdictStyle(this.label, this.subtitle);
}

VerdictStyle verdictStyle(VerdictLevel v) => switch (v) {
      VerdictLevel.red => const VerdictStyle('红 · 立刻停用 / 立刻就医', '不要在家处理，先就医或停用'),
      VerdictLevel.yellow => const VerdictStyle('黄 · 可在家观察 / 慎做，需复评', '按下面做，并留意升级为红的信号'),
      VerdictLevel.green => const VerdictStyle('绿 · 按此做', '给做法与下次复评'),
      VerdictLevel.gray => const VerdictStyle('灰 · 不可信 / 不适用', '数字被遮住，只看说明'),
    };

/// B3 置信级显示规则：
/// B → 可给数值或区间；C → 只给区间或方向；D → 不出数字。
/// 返回 true 表示"该数值可以显示"。
bool canShowNumber(Grade? g, {bool isDose = false}) {
  if (isDose) return false; // 剂量永不显示（公众端红线，与置信无关）
  if (g == null) return false;
  return g == Grade.b;
}

/// C 级：只允许渲染区间文本（不接受单点值）。
/// 把单点值转成"待校准"的区间表达，防止界面误把单点值当确定值。
String cGradeDisplay(Grade? g, {String? single, String? range, bool isDose = false}) {
  if (isDose) return '（本卡不出剂量）';
  if (g == Grade.b) {
    return single ?? range ?? '（无值）';
  }
  if (g == Grade.c) {
    // 只给区间或方向；把单点值降级成"待校准"的模糊表达（不给单点数字）
    if (range != null) return '$range（区间，待本地校准）';
    return single != null ? '（待本地校准，只给方向）' : '（只给方向，待本地校准）';
  }
  return '（不出数字，仅给方向）';
}

/// 全卡剂量文本断言（B3）：公众端不允许出现剂量单位。
/// 用于 golden 与界面自检；命中即视为 bug。
final RegExp kDosePattern = RegExp(r'(\b\d+(\.\d+)?\s*(mg|μg|ug|ml|g)\b)|mg/kg|毫克|微克', caseSensitive: false);

bool cardHasDoseText(String text) => kDosePattern.hasMatch(text);
