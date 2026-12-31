// 参数包热更新闭环：包格式（schema 2 含 kb）→ 落盘（DirectoryParamStore）→ 启动读取 active → 回滚。
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/param_pack.dart';
import 'package:yushi/core/pt.dart';
import 'package:yushi/ui/kb.dart';
import 'package:yushi/update/params_loader_io.dart';
import 'package:yushi/update/prod.dart';

Map<String, dynamic> _p(String n) =>
    (jsonDecode(File('../params/$n.json').readAsStringSync()) as Map).cast<String, dynamic>();

ParamPack _pack({String version = 'params-0.4.0', String ptVer = 'pt-0.4.0'}) {
  final pt = _p('pt');
  pt['version'] = ptVer;
  return ParamPack(
    version: version,
    schemaVersion: kParamPackFormatVersion,
    dt: _p('dt'),
    pt: pt,
    xm: _p('xm'),
    kb: _p('kb'),
  );
}

void main() {
  late Directory tmp;
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('yushi_pack_');
  });
  tearDown(() async {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  test('ParamPack schema 2 往返：dt/pt/xm/kb 一致；坏格式与空 kb 返回 null', () {
    final pack = _pack();
    final parsed = ParamPack.tryParse(pack.encodePretty());
    expect(parsed, isNotNull);
    expect(parsed!.schemaVersion, 2);
    expect(parsed.version, 'params-0.4.0');
    expect(parsed.pt['version'], 'pt-0.4.0');
    expect(parsed.dt['version'], 'dt-0.4.0');
    expect(parsed.xm['version'], 'xm-0.4.0');
    expect(parsed.kb['version'], 'kb-1.1.0');
    // 包内 kb 可直接解析成知识库对象（热更后 UI 用的同一入口）。
    final kb = KbData.fromJson(parsed.kb);
    expect(kb.version, 'kb-1.1.0');
    expect(kb.entries.length, 583);

    expect(ParamPack.tryParse('not json'), null);
    expect(ParamPack.tryParse(jsonEncode({'format': 'other'})), null);
    expect(ParamPack.tryParse(jsonEncode({'format': 'yushi-params', 'schema_version': 9})), null);
    // schema 2 缺 kb / kb 为空 → 视为损坏，回退内置包。
    final noKb = jsonDecode(pack.encodePretty()) as Map<String, dynamic>;
    noKb.remove('kb');
    expect(ParamPack.tryParse(jsonEncode(noKb)), null);
  });

  test('schema 1 旧包仍可读：kb 为空，回退 assets', () {
    final old = ParamPack(version: 'params-0.3.2', schemaVersion: 1, dt: _p('dt'), pt: _p('pt'), xm: _p('xm'));
    final raw = old.encodePretty();
    expect(raw.contains('"kb"'), false); // 旧结构不写 kb 字段
    final parsed = ParamPack.tryParse(raw);
    expect(parsed, isNotNull);
    expect(parsed!.schemaVersion, 1);
    expect(parsed.kb.isEmpty, true);
    expect(parsed.pt['version'], 'pt-0.4.0');
  });

  test('derivePackVersion：取四册最大数字版本（含 kb 抬版）', () {
    final dt = _p('dt'), pt = _p('pt'), xm = _p('xm'), kb = _p('kb');
    expect(derivePackVersion(dt, pt, xm), 'params-0.4.0');
    // kb-1.1.0 高于三册 0.4.0 → 含 kb 时取 max = params-1.1.0（kb 抬版）
    expect(derivePackVersion(dt, pt, xm, kb: kb), 'params-1.1.0');
    expect(derivePackVersion({}, {}, {}, kb: {'version': 'kb-0.9.0'}), 'params-0.9.0');
    expect(derivePackVersion({'version': 'dt-0.4.0'}, pt, xm), 'params-0.4.0');
    expect(derivePackVersion({}, {}, {}), 'params-0.0.0');
  });

  test('落盘 → loadActiveParamPack 读到含 kb 的包；无包返回 null', () async {
    expect(await loadActiveParamPack(root: tmp), null); // 空目录

    final store = DirectoryParamStore(tmp);
    final pack = _pack();
    final bytes = utf8.encode(pack.encodePretty());
    await store.apply('params-0.4.0', Uint8List.fromList(bytes), sha256HexBytes(bytes), prev: 'params-0.3.2');

    final got = await loadActiveParamPack(root: tmp);
    expect(got, isNotNull);
    expect(got!.version, 'params-0.4.0');
    expect(got.pt['version'], 'pt-0.4.0');
    expect(got.kb['version'], 'kb-1.1.0');
    expect(KbData.fromJson(got.kb).entries.length, 583);
    expect(await activeParamPackSha(root: tmp), sha256HexBytes(bytes));
    expect(await prevParamPackVersion(root: tmp), 'params-0.3.2');
  });

  test('回滚：先 apply 两版 → rollbackParamPack 回到上一版（kb 同步回退）', () async {
    final store = DirectoryParamStore(tmp);
    final p1 = _pack(version: 'params-0.3.1', ptVer: 'pt-0.3.1');
    p1.kb['version'] = 'kb-0.8.0'; // 旧版 kb，回滚后应回到它
    final kb2 = _p('kb');
    kb2['version'] = 'kb-0.9.0';
    final p2 = ParamPack(
      version: 'params-0.4.0',
      schemaVersion: 2,
      dt: p1.dt,
      pt: p1.pt,
      xm: p1.xm,
      kb: kb2,
    );
    final b1 = utf8.encode(p1.encodePretty());
    final b2 = utf8.encode(p2.encodePretty());
    await store.apply('params-0.3.1', Uint8List.fromList(b1), sha256HexBytes(b1), prev: 'params-0.3.0');
    await store.apply('params-0.4.0', Uint8List.fromList(b2), sha256HexBytes(b2), prev: 'params-0.3.1');

    expect((await loadActiveParamPack(root: tmp))!.kb['version'], 'kb-0.9.0');
    final back = await rollbackParamPack(root: tmp);
    expect(back, 'params-0.3.1');
    final got = await loadActiveParamPack(root: tmp);
    expect(got!.version, 'params-0.3.1');
    expect(got.pt['version'], 'pt-0.3.1');
    expect(got.kb['version'], 'kb-0.8.0');
  });

  test('回滚：没有 prev 时返回 null（不崩）', () async {
    final store = DirectoryParamStore(tmp);
    final b = utf8.encode(_pack().encodePretty());
    await store.apply('params-0.3.2', Uint8List.fromList(b), sha256HexBytes(b));
    expect(await rollbackParamPack(root: tmp), null);
  });

  test('端到端：落盘的 0.4.0 包让内核按新参数出卡（卡面 paramVersion 变）', () async {
    final store = DirectoryParamStore(tmp);
    final pack = _pack();
    final b = utf8.encode(pack.encodePretty());
    await store.apply('params-0.4.0', Uint8List.fromList(b), sha256HexBytes(b), prev: 'params-0.3.2');
    final got = (await loadActiveParamPack(root: tmp))!;
    final card = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '美洛昔康'), got.pt, ts: 1);
    expect(card.paramVersion, 'pt-0.4.0'); // 用的是热更包里的 pt，而不是内置
  });
}
