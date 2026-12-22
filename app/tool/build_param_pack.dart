// 打「参数包」：把四册 dt/pt/xm/kb 合成一个统一包（A 通道签名/分发用）。
//
// 用法（在 app/ 下）：
//   dart run tool/build_param_pack.dart [--out ../dist/params-pack.json] [--version params-0.4.0]
//
// 不传 --version 时按各册各自 version 取最大数字版本自动推（params-x.y.z）。
// 产物结构见 lib/core/param_pack.dart：
//   {format, version, schema_version:2, dt, pt, xm, kb}
// 之后用 tool/sign_manifest.dart 对该文件签名出 manifest.json。

import 'dart:convert';
import 'dart:io';

import 'package:yushi/core/param_pack.dart';

void main(List<String> args) {
  String out = '../dist/params-pack.json';
  String? version;
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--out' && i + 1 < args.length) out = args[++i];
    if (args[i] == '--version' && i + 1 < args.length) version = args[++i];
  }
  Map<String, dynamic> read(String path) =>
      (jsonDecode(File(path).readAsStringSync()) as Map).cast<String, dynamic>();
  final dt = read('../params/dt.json');
  final pt = read('../params/pt.json');
  final xm = read('../params/xm.json');
  final kb = read('../params/kb.json');
  final pack = ParamPack(
    version: version ?? derivePackVersion(dt, pt, xm, kb: kb),
    schemaVersion: kParamPackFormatVersion,
    dt: dt,
    pt: pt,
    xm: xm,
    kb: kb,
  );
  final f = File(out);
  f.parent.createSync(recursive: true);
  f.writeAsStringSync(pack.encodePretty());
  print('已写 $out');
  print('包版本 ${pack.version}（dt ${dt['version']} / pt ${pt['version']} / xm ${xm['version']} / kb ${kb['version']}）');
  print('schema ${pack.schemaVersion} · 知识库 ${(kb['entries'] as List?)?.length ?? 0} 条');
  print('大小 ${f.lengthSync()} 字节');
}
