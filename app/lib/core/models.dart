// 喻式法内核公共数据模型（纯 Dart，无 IO / 无时钟 / 无随机）
// 版本号随 payload 上卡，用于回放。

const String kKernelVersion = 'kernel-0.3.0';
const String kSchemaVersion = 'schema-1';

/// 卡片处置四态（B2 / B3 的落地）
enum VerdictLevel { red, yellow, green, gray }

String verdictName(VerdictLevel v) => switch (v) {
      VerdictLevel.red => 'RED',
      VerdictLevel.yellow => 'YELLOW',
      VerdictLevel.green => 'GREEN',
      VerdictLevel.gray => 'GRAY',
    };

/// 置信级（体系无 A 级；A 只由机构授予，公众端不臆造）
enum Grade { b, c, d }

String gradeName(Grade g) => switch (g) {
      Grade.b => 'B',
      Grade.c => 'C',
      Grade.d => 'D',
    };

/// 一行依据：原文节号 + 命中参数 + 值 + 置信级
class BasisItem {
  final String ref; // 原文出处，如 "08-药疗 B.7.3"
  final String param; // 命中参数/条款
  final String? value; // 显示值（可空）
  final Grade? grade; // 置信级（可空）
  final String? source; // 可选补充（如 "A.9 示例2"）

  const BasisItem({
    required this.ref,
    required this.param,
    this.value,
    this.grade,
    this.source,
  });

  Map<String, dynamic> toJson() => {
        'ref': ref,
        'param': param,
        if (value != null) 'value': value,
        if (grade != null) 'grade': gradeName(grade!),
        if (source != null) 'source': source,
      };

  factory BasisItem.fromJson(Map<String, dynamic> j) => BasisItem(
        ref: j['ref'] as String? ?? '',
        param: j['param'] as String? ?? '',
        value: j['value'] as String?,
        grade: gradeFromName(j['grade'] as String?),
        source: j['source'] as String?,
      );

  static Grade? gradeFromName(String? s) => switch (s) {
        'B' => Grade.b,
        'C' => Grade.c,
        'D' => Grade.d,
        _ => null,
      };
}

/// 一条做法
class ActionItem {
  final String doThis; // 怎么做（人话，<=2 行）
  final String? when; // 什么时候 / 频次
  final String? whyRef; // 原文依据

  const ActionItem({required this.doThis, this.when, this.whyRef});

  Map<String, dynamic> toJson() => {
        'do': doThis,
        if (when != null) 'when': when,
        if (whyRef != null) 'why_ref': whyRef,
      };

  factory ActionItem.fromJson(Map<String, dynamic> j) => ActionItem(
        doThis: j['do'] as String? ?? '',
        when: j['when'] as String?,
        whyRef: j['why_ref'] as String?,
      );
}

/// 谱系：字段 → observed / inferred / translated / default
class Provenance {
  final Map<String, String> fields;
  const Provenance(this.fields);
  Map<String, dynamic> toJson() => Map<String, dynamic>.from(fields);
}

/// 内核统一输出（唯一真源，UI 只读它）
class CardPayload {
  final String module; // DT / PT / XM
  final String cardId; // 由 inputHash + kernel + params 得出（确定性）
  final int ts; // 由调用方传入（内核不读时钟）

  final VerdictLevel level;
  final String headline;
  final List<String> redlines;
  final Map<String, String> gates; // 如 {"G1":"n/a","G2":"fail"}

  final List<ActionItem> actions;
  final List<BasisItem> basis;
  final Provenance provenance;

  final String kernelVersion;
  final String paramVersion;
  final String schemaVersion;
  final String inputHash;
  final String payloadHash;

  const CardPayload({
    required this.module,
    required this.cardId,
    required this.ts,
    required this.level,
    required this.headline,
    required this.redlines,
    required this.gates,
    required this.actions,
    required this.basis,
    required this.provenance,
    required this.kernelVersion,
    required this.paramVersion,
    required this.schemaVersion,
    required this.inputHash,
    required this.payloadHash,
  });

  Map<String, dynamic> toJson() => {
        'meta': {
          'card_id': cardId,
          'ts': ts,
          'module': module,
          'kernel_version': kernelVersion,
          'param_pack_version': paramVersion,
          'schema_version': schemaVersion,
        },
        'verdict': {
          'level': verdictName(level),
          'headline': headline,
          'redlines': redlines,
          'gates': gates,
        },
        'actions': actions.map((a) => a.toJson()).toList(),
        'basis': basis.map((b) => b.toJson()).toList(),
        'provenance': provenance.toJson(),
        'hashes': {'input': inputHash, 'payload': payloadHash},
      };

  /// 从落库的 payload JSON 还原卡面（历史账本用；不做任何计算，只读）
  factory CardPayload.fromJson(Map<String, dynamic> j) {
    final meta = (j['meta'] as Map?)?.cast<String, dynamic>() ?? {};
    final verdict = (j['verdict'] as Map?)?.cast<String, dynamic>() ?? {};
    final hashes = (j['hashes'] as Map?)?.cast<String, dynamic>() ?? {};
    final lvl = switch (verdict['level'] as String?) {
      'RED' => VerdictLevel.red,
      'YELLOW' => VerdictLevel.yellow,
      'GREEN' => VerdictLevel.green,
      _ => VerdictLevel.gray,
    };
    final gatesRaw = (verdict['gates'] as Map?)?.cast<String, dynamic>() ?? {};
    return CardPayload(
      module: meta['module'] as String? ?? '',
      cardId: meta['card_id'] as String? ?? '',
      ts: (meta['ts'] as num?)?.toInt() ?? 0,
      level: lvl,
      headline: verdict['headline'] as String? ?? '',
      redlines: ((verdict['redlines'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      gates: {for (final e in gatesRaw.entries) e.key: e.value.toString()},
      actions: ((j['actions'] as List?) ?? const [])
          .map((e) => ActionItem.fromJson((e as Map).cast<String, dynamic>()))
          .toList(),
      basis: ((j['basis'] as List?) ?? const [])
          .map((e) => BasisItem.fromJson((e as Map).cast<String, dynamic>()))
          .toList(),
      provenance: Provenance(
          ((j['provenance'] as Map?) ?? const {}).map((k, v) => MapEntry(k.toString(), v.toString()))),
      kernelVersion: meta['kernel_version'] as String? ?? '',
      paramVersion: meta['param_pack_version'] as String? ?? '',
      schemaVersion: meta['schema_version'] as String? ?? '',
      inputHash: hashes['input'] as String? ?? '',
      payloadHash: hashes['payload'] as String? ?? '',
    );
  }
}
