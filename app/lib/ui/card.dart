// 一屏卡五段（固定顺序）：
// ① 结论（色 + 一句话）② 现在怎么做 ③ 什么情况立刻就医/停用 ④ 依据（可展开）⑤ 版本与回放

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/recheck.dart';
import 'policy.dart';

class CardView extends StatelessWidget {
  final CardPayload payload;
  final VoidCallback? onReplay;
  final VoidCallback? onFeedback;
  /// 可选：打开"解释器"（按卡面结论映射到最相关场景）
  final VoidCallback? onExplain3D;
  /// 可选：复查节点（由调用方用参数包算好传入；不传则不显示）
  final RecheckInfo? recheck;
  final int? nowMs;
  /// 可选：相关知识条目（由调用方按卡面文本匹配知识库传入）
  final List<String> relatedTitles;
  final VoidCallback? onOpenKb;
  const CardView({super.key, required this.payload, this.onReplay, this.onFeedback, this.onExplain3D, this.recheck, this.nowMs, this.relatedTitles = const [], this.onOpenKb});

  Color _color(VerdictLevel v) => switch (v) {
        VerdictLevel.red => Colors.red.shade700,
        VerdictLevel.yellow => Colors.amber.shade800,
        VerdictLevel.green => Colors.green.shade700,
        VerdictLevel.gray => Colors.grey.shade600,
      };

  @override
  Widget build(BuildContext context) {
    final style = verdictStyle(payload.level);
    final col = _color(payload.level);
    final isRed = payload.level == VerdictLevel.red;
    final isGray = payload.level == VerdictLevel.gray;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ① 结论
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: col.withValues(alpha: 0.08),
            border: Border.all(color: col, width: 1.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(style.label, style: TextStyle(color: col, fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 4),
              Text(payload.headline, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(style.subtitle, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // ③ 红线（命中红线时置顶且卡面只有这一段；其余情况也显示提醒）
        if (payload.redlines.isNotEmpty) ...[
          _section(
            '${isRed ? '立刻就医 / 停用' : '什么情况立刻就医 / 停用'}',
            Icons.warning_amber_rounded,
            Colors.red.shade700,
            payload.redlines
                .map((r) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('· $r', style: const TextStyle(fontSize: 14, height: 1.4)),
                    ))
                .toList(),
          ),
          const SizedBox(height: 12),
        ],

        // ② 现在怎么做（红卡只显示红线与就医指引，不显示方案）
        if (!isRed)
          _section(
            '现在怎么做',
            Icons.checklist,
            col,
            payload.actions.asMap().entries.map((e) {
              final a = e.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${e.key + 1}. ${a.doThis}', style: const TextStyle(fontSize: 14, height: 1.4)),
                    if (a.when != null)
                      Text('   ${a.when}', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                  ],
                ),
              );
            }).toList(),
          ),
        if (!isRed) const SizedBox(height: 12),

        // ④ 依据（可展开）
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('依据（点开：命中条款 / 置信级 / 原文节号）', style: TextStyle(fontSize: 14)),
          children: payload.basis.map((b) {
            final g = b.grade;
            final valueText = g == Grade.b
                ? (b.value ?? '')
                : (g == Grade.c ? '' : '');
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('· ${b.param}', style: const TextStyle(fontSize: 13)),
                  Text(
                    '  ${b.ref}${g != null ? ' · 置信 ${gradeName(g)}' : ''}'
                    '${g == Grade.c ? '（只作区间/方向参考，待本地校准）' : ''}'
                    '${g == Grade.d ? '（不出数字）' : ''}',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                  ),
                  if (valueText.isNotEmpty && canShowNumber(g))
                    Text('  $valueText', style: const TextStyle(fontSize: 12)),
                ],
              ),
            );
          }).toList(),
        ),

        // ⑤ 版本与回放
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('内核 ${payload.kernelVersion} · 参数包 ${payload.paramVersion} · ${payload.schemaVersion}',
                  style: const TextStyle(fontSize: 11)),
              Text('输入哈希 ${payload.inputHash.substring(0, 16)}…',
                  style: const TextStyle(fontSize: 11)),
              Text('输出哈希 ${payload.payloadHash.substring(0, 16)}…',
                  style: const TextStyle(fontSize: 11)),
              const SizedBox(height: 6),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: onReplay,
                    icon: const Icon(Icons.replay, size: 16),
                    label: const Text('重算校验'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: onFeedback,
                    icon: const Icon(Icons.edit_note, size: 16),
                    label: const Text('记录反馈'),
                  ),
                ],
              ),
              if (onExplain3D != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: OutlinedButton.icon(
                    onPressed: onExplain3D,
                    icon: const Icon(Icons.accessibility_new, size: 16),
                    label: const Text('解释：为什么如此、怎么如此'),
                  ),
                ),
              if (relatedTitles.isNotEmpty && onOpenKb != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: onOpenKb,
                      icon: const Icon(Icons.menu_book_outlined, size: 16),
                      label: Text('相关知识：${relatedTitles.join(' / ')}'),
                    ),
                  ),
                ),
              if (recheck != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(children: [
                    Icon(Icons.event_repeat, size: 14, color: Colors.grey.shade700),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '建议复查：${fmtRecheckDate(recheck!.dueAtMs)}（${recheckStatusText(recheck!, nowMs ?? DateTime.now().millisecondsSinceEpoch)}）· ${recheck!.ref}',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                      ),
                    ),
                  ]),
                ),
              if (payload.module == 'PT' && !isGray)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('本卡不构成执业兽医处方；判断权在执业兽医。',
                      style: TextStyle(fontSize: 11, color: Colors.black54)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _section(String title, IconData icon, Color color, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: color)),
        ]),
        const SizedBox(height: 6),
        ...children,
      ],
    );
  }
}
