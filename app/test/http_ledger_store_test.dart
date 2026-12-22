// 远端存储实现（HttpLedgerStore）测试：用 MockClient 验证 REST 契约与接口一致性。
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:yushi/core/dt.dart';
import 'package:yushi/data/http_ledger_store.dart';
import 'package:yushi/data/ledger_store.dart';

void main() {
  const dtParams = {
    'version': 'dt-0.3.0',
    'transition': {
      'dog': {'days_min': 7, 'days_max': 10, 'v_max_pct_per_day': 10},
      'cat': {'days_min': 7, 'days_max': 14, 'v_max_pct_per_day': 8},
    },
    'dog': {
      'size_classes': {
        'small': {'label': '小型犬', 'roles': {'jun': [40, 50], 'chen': [15, 25], 'zuo': [10, 15], 'shi': [0, 5]}, 'dm_pct_bw': [3.5, 5.0], 'meals_per_day': [2, 3]},
        'medium': {'label': '中型犬', 'roles': {'jun': [40, 50], 'chen': [15, 25], 'zuo': [10, 15], 'shi': [0, 5]}, 'dm_pct_bw': [2.5, 3.5], 'meals_per_day': [2, 2]},
        'large': {'label': '大型犬', 'roles': {'jun': [40, 50], 'chen': [15, 25], 'zuo': [10, 15], 'shi': [0, 5]}, 'dm_pct_bw': [2.0, 3.0], 'meals_per_day': [2, 3], 'gdv': {'single_meal_max_pct': 35, 'exercise_gap_min': 60, 'immediate_water_max_ml': 200}},
      }
    },
    'cat': {'roles': {'jun': [45, 55], 'chen': [10, 30], 'zuo': [0, 5], 'shi': [0, 5]}, 'dm_pct_bw': [4, 6], 'meals_per_day': [3, 5], 'hard_limits': {'taurine_mg_per_day_min': 200, 'carbs_pct_dm_max': 10}},
  };

  test('kind == http', () {
    final s = HttpLedgerStore('http://x', client: MockClient((_) async => http.Response('{}', 200)));
    expect(s.kind, 'http');
    expect((s as LedgerStore).kind, 'http');
  });

  test('addCard 409 → LedgerConflictException（同 id 不覆盖）', () async {
    final client = MockClient((req) async {
      expect(req.url.path, '/cards');
      return http.Response('{"error":"conflict"}', 409);
    });
    final s = HttpLedgerStore('http://api', client: client);
    final p = dtCompute(const DtInput(species: 'cat', weightKg: 4.0), dtParams, ts: 1).payload;
    await expectLater(
        s.addCard(p, input: {'species': 'cat'}), throwsA(isA<LedgerConflictException>()));
  });

  test('addCard 201 正常；payload 字段齐全', () async {
    late String body;
    final client = MockClient((req) async {
      body = req.body;
      return http.Response('{"ok":true}', 201);
    });
    final s = HttpLedgerStore('http://api', client: client);
    final p = dtCompute(const DtInput(species: 'cat', weightKg: 4.0), dtParams, ts: 1).payload;
    await s.addCard(p, petId: 7, input: {'species': 'cat'});
    final j = (jsonDecode(body) as Map);
    expect(j['id'], p.cardId);
    expect(j['module'], 'DT');
    expect(j['payload_hash'], p.payloadHash);
    expect(j['pet_id'], 7);
  });

  test('listCards 解析；latestPet 404 返回 null', () async {
    final client = MockClient((req) async {
      if (req.url.path == '/cards') {
        return http.Response('[{"id":"C1"},{"id":"C2"}]', 200);
      }
      if (req.url.path == '/pets/9/latest') {
        return http.Response('', 404);
      }
      return http.Response('{}', 404);
    });
    final s = HttpLedgerStore('http://api', client: client);
    expect((await s.listCards()).length, 2);
    expect(await s.latestPet(9), null);
  });

  test('importAll format 校验；合法则 POST /import', () async {
    var posted = false;
    final client = MockClient((req) async {
      if (req.url.path == '/import') {
        posted = true;
        return http.Response('{"ok":true}', 200);
      }
      return http.Response('', 404);
    });
    final s = HttpLedgerStore('http://api', client: client);
    await expectLater(s.importAll({'format': 'bad'}), throwsFormatException);
    await s.importAll({'format': 'yushi-ledger', 'tables': {}});
    expect(posted, true);
  });

  test('Authorization 头带上 token', () async {
    String? auth;
    final client = MockClient((req) async {
      auth = req.headers['Authorization'];
      return http.Response('[]', 200);
    });
    final s = HttpLedgerStore('http://api', client: client, token: 'T0KEN');
    await s.listCards();
    expect(auth, 'Bearer T0KEN');
  });
}
