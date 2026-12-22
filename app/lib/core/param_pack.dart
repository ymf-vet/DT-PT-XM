// 参数包（A 通道）统一包格式：四册（dt/pt/xm/kb）合一，可签名、可校验、可原子切换。
// 纯 Dart：无 IO / 无时钟 / 无随机。
//
// schema 1（旧）：{format, version, schema_version:1, dt, pt, xm}
// schema 2（当前）：{format, version, schema_version:2, dt, pt, xm, kb}
//   kb 为知识库原始 JSON（version / disclaimer / license_note / entries），随包一起热更。
//   tryParse 同时接受 1/2：老包继续可读，读不到 kb 时上层回退 assets。
// manifest 里的 sha256 是对「整个文件字节」算的；signature 签的是 "sha256:version"。

import 'dart:convert';

const String kParamPackFormat = 'yushi-params';
/// 当前生成的包 schema。
const int kParamPackFormatVersion = 2;
/// 仍可读取的最低包 schema（旧包兼容）。
const int kParamPackFormatVersionMin = 1;

class ParamPack {
  final String version; // 包版本，如 params-0.4.0
  final int schemaVersion;
  final Map<String, dynamic> dt;
  final Map<String, dynamic> pt;
  final Map<String, dynamic> xm;
  /// 知识库原始 JSON；schema 1 旧包中没有此字段，默认空（上层回退 assets）。
  final Map<String, dynamic> kb;

  const ParamPack({
    required this.version,
    required this.schemaVersion,
    required this.dt,
    required this.pt,
    required this.xm,
    this.kb = const <String, dynamic>{},
  });

  Map<String, dynamic> toJson() => {
        'format': kParamPackFormat,
        'version': version,
        'schema_version': schemaVersion,
        'dt': dt,
        'pt': pt,
        'xm': xm,
        // 旧 schema 包保持原结构，不写 kb 字段。
        if (schemaVersion >= 2) 'kb': kb,
      };

  String encodePretty() => const JsonEncoder.withIndent('  ').convert(toJson());

  /// 解析包；格式/版本不对返回 null（不抛异常）。
  static ParamPack? tryParse(String raw) {
    try {
      final j = (jsonDecode(raw) as Map).cast<String, dynamic>();
      if (j['format'] != kParamPackFormat) return null;
      final sv = (j['schema_version'] as num?)?.toInt();
      if (sv == null || sv < kParamPackFormatVersionMin || sv > kParamPackFormatVersion) return null;
      final dt = (j['dt'] as Map?)?.cast<String, dynamic>();
      final pt = (j['pt'] as Map?)?.cast<String, dynamic>();
      final xm = (j['xm'] as Map?)?.cast<String, dynamic>();
      final ver = j['version'] as String?;
      if (dt == null || pt == null || xm == null || ver == null || ver.isEmpty) return null;
      final kb = (j['kb'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
      // schema 2 必须真的带 kb；带空 kb 的包视为损坏，回退内置 assets。
      if (sv >= 2 && kb.isEmpty) return null;
      return ParamPack(version: ver, schemaVersion: sv, dt: dt, pt: pt, xm: xm, kb: kb);
    } catch (_) {
      return null;
    }
  }
}

/// 从各册自己的 version（dt-0.4.0 / pt-0.4.0 / xm-0.4.0 / kb-0.2.0）取最大数字版本
/// → "params-0.4.0"。kb 可选，兼容旧调用方（三册）。
String derivePackVersion(
  Map<String, dynamic> dt, Map<String, dynamic> pt, Map<String, dynamic> xm, {
  Map<String, dynamic>? kb,
}) {
  final nums = <List<int>>[];
  for (final m in [dt, pt, xm, if (kb != null) kb]) {
    final v = m['version'] as String? ?? '';
    final mt = RegExp(r'(\d+)\.(\d+)\.(\d+)').firstMatch(v);
    if (mt != null) {
      nums.add([int.parse(mt.group(1)!), int.parse(mt.group(2)!), int.parse(mt.group(3)!)]);
    }
  }
  if (nums.isEmpty) return 'params-0.0.0';
  nums.sort((a, b) {
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i].compareTo(b[i]);
    }
    return 0;
  });
  final top = nums.last;
  return 'params-${top[0]}.${top[1]}.${top[2]}';
}
