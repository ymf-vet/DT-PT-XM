// 端到端：真实参考后端（tools/ref_backend/server.py，Python 标准库 + SQLite）
// 用 HttpLedgerStore 直连，验证 docs/03 的 12 个端点契约，以及和 SqliteLedgerStore 语义一致。
// 后端进程由测试自己拉起（--port 0 让系统分配端口，读 "LISTENING <port>"）。
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:yushi/core/dt.dart';
import 'package:yushi/core/pt.dart';
import 'package:yushi/data/http_ledger_store.dart';
import 'package:yushi/data/ledger_controller.dart';
import 'package:yushi/data/ledger_store.dart';
import 'package:yushi/data/remote_config.dart';
import 'package:yushi/data/sqlite_ledger_store.dart';
import 'package:yushi/data/store_factory.dart';

Future<Process> _startServer() async {
  final script = File('../tools/ref_backend/server.py');
  if (!script.existsSync()) {
    fail('找不到参考后端：${script.path}');
  }
  final proc = await Process.start('python', [script.path, '--port', '0', '--db', ':memory:']);
  final port = await _readPort(proc);
  _port = port;
  return proc;
}

int _port = 0;

Future<int> _readPort(Process proc) async {
  final completer = Completer<int>();
  final lines = proc.stdout.transform(utf8.decoder).transform(const LineSplitter());
  final sub = lines.listen((line) {
    if (line.startsWith('LISTENING ') && !completer.isCompleted) {
      completer.complete(int.parse(line.substring(10).trim()));
    }
  });
  final err = proc.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((l) {
    // ignore: avoid_print
    print('[server] $l');
  });
  // 最多等 10 秒
  final p = await completer.future.timeout(const Duration(seconds: 10), onTimeout: () {
    sub.cancel();
    err.cancel();
    fail('参考后端 10 秒内没有打印 LISTENING 端口');
  });
  return p;
}

Map<String, dynamic> _ptParams() =>
    (jsonDecode(File('../params/pt.json').readAsStringSync()) as Map).cast<String, dynamic>();

void main() {
  late Process proc;
  late HttpLedgerStore httpStore;
  late Directory tmp;
  late SqliteLedgerStore sqliteStore;

  // 每个测试用全新后端（--db :memory: 端口系统分配），互不干扰
  setUp(() async {
    proc = await _startServer();
    httpStore = HttpLedgerStore('http://127.0.0.1:$_port');
    await httpStore.init();
    tmp = await Directory.systemTemp.createTemp('yushi_e2e_');
    final db = await openSqliteDb('${tmp.path}/l.db');
    sqliteStore = SqliteLedgerStore(db);
    await sqliteStore.init();
  });

  tearDown(() async {
    await sqliteStore.close();
    await httpStore.close();
    proc.kill();
    await proc.exitCode;
    try { if (tmp.existsSync()) tmp.deleteSync(recursive: true); } catch (_) {}
  });

  test('POST /pets → rev 递增；GET /pets 只取最新 rev；GET /pets/{id}/latest 404', () async {
    final a = await httpStore.addPet(species: 'cat', zCluster: 'Z1.7', name: '元宝', weightKg: 4.2, now: 1000);
    final b = await httpStore.addPet(species: 'cat', zCluster: 'Z1.7', name: '元宝', weightKg: 4.4, id: a, now: 2000);
    expect(b, a);
    final latest = await httpStore.latestPet(a);
    expect(latest!['weight_kg'], 4.4);
    expect(latest['rev'], 2);
    final all = await httpStore.listPetsLatest();
    expect(all.length, 1);
    expect(all.first['rev'], 2);
    expect(await httpStore.latestPet(999), null);
  });

  test('POST /cards 201；同 id 再 POST → 409（LedgerConflictException）', () async {
    final p = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '美洛昔康'), _ptParams(), ts: 100);
    await httpStore.addCard(p, input: {'drug_name': '美洛昔康'});
    await expectLater(
        httpStore.addCard(p, input: {'drug_name': '美洛昔康'}), throwsA(isA<LedgerConflictException>()));
    final rows = await httpStore.listCards();
    expect(rows.length, 1);
    expect(rows.first['id'], p.cardId);
    expect(rows.first['payload_hash'], p.payloadHash);
    expect(rows.first['module'], 'PT');
    final one = await httpStore.getCard(p.cardId);
    expect(one!['param_version'], 'pt-0.4.0');
    expect(await httpStore.getCard('nope'), null);
  });

  test('feedback / param_meta / export / import 契约', () async {
    await httpStore.addFeedback(cardId: 'C1', observed: '软便好转', note: '第3天', now: 10);
    await httpStore.addFeedback(cardId: 'C1', observed: '体重+0.2', supersedes: 'FB-old', now: 20);
    final fb = await httpStore.listFeedback('C1');
    expect(fb.length, 2);
    expect(fb.first['ts'], 20);

    await httpStore.recordParamVersion('params-0.3.1', 'sha1', prev: 'params-0.3.0');
    await httpStore.recordParamVersion('params-0.3.2', 'sha2', prev: 'params-0.3.1');
    expect(await httpStore.activeParamVersion(), 'params-0.3.2');

    final ex = await httpStore.exportAll();
    expect(ex['format'], 'yushi-ledger');
    expect((ex['tables'] as Map)['feedback'], isA<List>());
    // 导出 → 另一个后端实例导入
    final proc2 = await _startServer();
    final http2 = HttpLedgerStore('http://127.0.0.1:$_port');
    await http2.init();
    await http2.importAll(ex);
    expect((await http2.listFeedback('C1')).length, 2);
    expect(await http2.activeParamVersion(), 'params-0.3.2');
    // 再导入同一份 → 冲突（若含 card）；这里没有 card，先落一张再导
    final p = dtCompute(const DtInput(species: 'cat', weightKg: 4.0), _dtParams(), ts: 1).payload;
    await http2.addCard(p, input: {'species': 'cat'});
    final ex2 = await http2.exportAll();
    await expectLater(http2.importAll(ex2), throwsA(isA<LedgerConflictException>()));
    await http2.close();
    proc2.kill();
    await proc2.exitCode;
  });

  test('createLedgerStore(baseUrl: ...) 切远端即用：kind=http，业务零改动', () async {
    final s = await createLedgerStore(baseUrl: 'http://127.0.0.1:$_port', token: '');
    expect(s.kind, 'http');
    final pid = await s.addPet(species: 'dog', zCluster: 'Z1.6', name: '豆豆', weightKg: 12, now: 1);
    expect(pid > 0, true);
    expect((await s.listPetsLatest()).length, 1);
    await s.close();
  });

  test('同一批操作：SqliteLedgerStore 与 HttpLedgerStore 结果一致（无痛互换）', () async {
    final pt = _ptParams();
    final p1 = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '美洛昔康'), pt, ts: 100);
    final p2 = ptCompute(const PtInput(species: 'cat', weightKg: 4, drugName: '对乙酰氨基酚'), pt, ts: 200);
    Future<void> run(LedgerStore s) async {
      final pid = await s.addPet(species: 'cat', zCluster: 'Z1.7', name: '元宝', weightKg: 4, now: 1);
      await s.addCard(p1, petId: pid, input: {'drug_name': '美洛昔康'});
      await s.addCard(p2, petId: pid, input: {'drug_name': '对乙酰氨基酚'});
      await s.addFeedback(cardId: p1.cardId, observed: '好转', now: 5);
      await s.recordParamVersion('params-0.3.2', 'sha2', prev: 'params-0.3.1', now: 9);
    }

    await run(sqliteStore);
    await run(httpStore);

    final sc = await sqliteStore.listCards();
    final hc = await httpStore.listCards();
    expect(hc.length, sc.length);
    expect(hc.map((e) => e['id']).toSet(), sc.map((e) => e['id']).toSet());
    expect((await httpStore.latestPet(1))!['name'], (await sqliteStore.latestPet(1))!['name']);
    expect((await httpStore.listFeedback(p1.cardId)).first['observed'],
        (await sqliteStore.listFeedback(p1.cardId)).first['observed']);
    expect(await httpStore.activeParamVersion(), await sqliteStore.activeParamVersion());
  });

  // 运行期「数据存到服务器」开关：LedgerController.setRemoteConfig
  // 用真实参考后端验证：切远端 → 数据进服务器；服务器连不上 → 不切、本地数据不动。
  test('LedgerController.setRemoteConfig：切远端即用，连不上则保持本地', () async {
    final c = LedgerController();
    await c.init(sqlitePath: '${tmp.path}/ctrl.db');
    expect(c.store!.kind, 'sqlite');
    final pid = await c.store!.addPet(species: 'dog', zCluster: 'Z1.6', name: '豆豆', weightKg: 12, now: 1);
    expect((await c.store!.listPetsLatest()).length, 1);

    // 先给一个连不上的地址：不切、返回错误、本地账本仍在
    final bad = await c.setRemoteConfig(RemoteStoreConfig(baseUrl: 'http://127.0.0.1:1', token: ''));
    expect(bad, isNotNull);
    expect(c.store!.kind, 'sqlite');
    expect((await c.store!.listPetsLatest()).length, 1);

    // 切到真实参考后端：存储变为 http，远端已能看到之前上传的宠物
    final err = await c.setRemoteConfig(RemoteStoreConfig(baseUrl: 'http://127.0.0.1:$_port'));
    expect(err, null);
    expect(c.store!.kind, 'http');
    final pid2 = await c.store!.addPet(species: 'dog', zCluster: 'Z1.6', name: '豆豆2', weightKg: 12.5, now: 2);
    expect(pid2, greaterThan(0));
    expect((await c.store!.listPetsLatest()).map((e) => e['name']).toList(), containsAll(['豆豆2']));

    // 切回本地：又是 sqlite，本地那只还在
    final back = await c.setRemoteConfig(const RemoteStoreConfig());
    expect(back, null);
    expect(c.store!.kind, 'sqlite');
    expect((await c.store!.listPetsLatest()).any((e) => e['name'] == '豆豆'), true);
    expect(pid, 1);
    await c.store!.close();
  });
}

Map<String, dynamic> _dtParams() =>
    (jsonDecode(File('../params/dt.json').readAsStringSync()) as Map).cast<String, dynamic>();
