#!/usr/bin/env python3
# 喻式法账本 · 参考远端后端（REST 契约的最小可运行实现）
#
# 目的：让 docs/03_远端存储接口.md 的 12 个端点真正跑起来，验证
#   「远端存储实现 REST 契约后，客户端切 YUSHI_STORE_BASE 即用」
# 以及 SqliteLedgerStore 与 HttpLedgerStore 的语义一致（只增 / 冲突 409 / rev 递增 / active 唯一）。
#
# 技术栈刻意选 Python 3 标准库 + SQLite：零依赖、单文件、任何机器可跑。
# 生产环境可换成 PostgreSQL / MySQL（schema/pg、schema/mysql 已就绪），契约不变。
#
# 用法：
#   python tools/ref_backend/server.py --port 8933 --db /tmp/yushi_ref.db [--token SECRET]
#   --port 0 → 由系统分配端口，启动后打印 "LISTENING <port>" 一行（测试用）。
#
# 端点（与 app/lib/data/http_ledger_store.dart 一一对应）：
#   POST /pets                 GET /pets            GET /pets/<id>/latest
#   POST /cards                GET /cards?limit=N   GET /cards/<id>
#   POST /feedback             GET /feedback?card_id=
#   POST /param_meta           GET /param_meta/active
#   GET  /export               POST /import

import argparse
import json
import os
import sqlite3
import sys
import threading
import time
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS pet (
  id         INTEGER NOT NULL,
  rev        INTEGER NOT NULL,
  name       TEXT,
  species    TEXT NOT NULL,
  z_cluster  TEXT NOT NULL,
  breed      TEXT,
  weight_kg  REAL,
  age_months INTEGER,
  neutered   INTEGER NOT NULL DEFAULT 0,
  conditions TEXT,
  food       TEXT,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (id, rev)
);
CREATE TABLE IF NOT EXISTS card (
  id             TEXT PRIMARY KEY,
  ts             INTEGER NOT NULL,
  module         TEXT NOT NULL,
  pet_id         INTEGER,
  input_json     TEXT NOT NULL,
  payload_json   TEXT NOT NULL,
  kernel_version TEXT NOT NULL,
  param_version  TEXT NOT NULL,
  schema_version TEXT NOT NULL,
  input_hash     TEXT NOT NULL,
  payload_hash   TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_card_ts ON card(ts);
CREATE INDEX IF NOT EXISTS idx_card_module ON card(module, ts);
CREATE TABLE IF NOT EXISTS feedback (
  id         TEXT PRIMARY KEY,
  card_id    TEXT NOT NULL,
  ts         INTEGER NOT NULL,
  observed   TEXT NOT NULL,
  note       TEXT,
  supersedes TEXT
);
CREATE INDEX IF NOT EXISTS idx_feedback_card ON feedback(card_id, ts);
CREATE TABLE IF NOT EXISTS param_meta (
  version      TEXT PRIMARY KEY,
  sha256       TEXT NOT NULL,
  applied_at   INTEGER NOT NULL,
  prev_version TEXT,
  status       TEXT NOT NULL DEFAULT 'active'
);
CREATE TABLE IF NOT EXISTS meta (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);
INSERT OR IGNORE INTO meta(key, value) VALUES ('schema_version', 'schema-1');
INSERT OR IGNORE INTO meta(key, value) VALUES ('kernel_version', 'kernel-0.3.0');
"""

TABLES = ['pet', 'card', 'feedback', 'param_meta', 'meta']


class LedgerDB:
    def __init__(self, path):
        self.path = path
        self.lock = threading.Lock()
        self.conn = sqlite3.connect(path, check_same_thread=False)
        self.conn.row_factory = sqlite3.Row
        self.conn.executescript(SCHEMA_SQL)
        self.conn.commit()

    def close(self):
        with self.lock:
            self.conn.close()

    # ── pet ─────────────────────────────────────────────
    def add_pet(self, b):
        with self.lock:
            cur = self.conn.cursor()
            pid = b.get('id')
            if pid is None:
                pid = (cur.execute('SELECT COALESCE(MAX(id),0) AS m FROM pet').fetchone()['m'] or 0) + 1
            pid = int(pid)
            rev = (cur.execute('SELECT COALESCE(MAX(rev),0) AS m FROM pet WHERE id=?', (pid,)).fetchone()['m'] or 0) + 1
            cur.execute(
                '''INSERT INTO pet(id, rev, name, species, z_cluster, breed, weight_kg, age_months,
                                  neutered, conditions, food, created_at)
                   VALUES (?,?,?,?,?,?,?,?,?,?,?,?)''',
                (pid, rev, b.get('name'), b.get('species'), b.get('z_cluster'), b.get('breed'),
                 b.get('weight_kg'), b.get('age_months'), 1 if b.get('neutered') else 0,
                 b.get('conditions'), b.get('food'),
                 b.get('created_at') or int(time.time() * 1000)))
            self.conn.commit()
            row = cur.execute('SELECT * FROM pet WHERE id=? AND rev=?', (pid, rev)).fetchone()
            return dict(row)

    def latest_pet(self, pid):
        with self.lock:
            row = self.conn.execute(
                'SELECT * FROM pet WHERE id=? ORDER BY rev DESC LIMIT 1', (int(pid),)).fetchone()
            return dict(row) if row else None

    def list_pets_latest(self):
        with self.lock:
            rows = self.conn.execute('SELECT * FROM pet ORDER BY id ASC, rev DESC').fetchall()
            seen, out = set(), []
            for r in rows:
                if r['id'] in seen:
                    continue
                seen.add(r['id'])
                out.append(dict(r))
            return out

    # ── card（只增）────────────────────────────────────
    def add_card(self, b):
        with self.lock:
            cur = self.conn.cursor()
            cid = b.get('id')
            if cur.execute('SELECT 1 FROM card WHERE id=?', (cid,)).fetchone():
                return False
            cur.execute(
                '''INSERT INTO card(id, ts, module, pet_id, input_json, payload_json,
                                   kernel_version, param_version, schema_version, input_hash, payload_hash)
                   VALUES (?,?,?,?,?,?,?,?,?,?,?)''',
                (cid, b.get('ts'), b.get('module'), b.get('pet_id'),
                 b.get('input_json'), b.get('payload_json'), b.get('kernel_version'),
                 b.get('param_version'), b.get('schema_version'), b.get('input_hash'),
                 b.get('payload_hash')))
            self.conn.commit()
            return True

    def list_cards(self, limit):
        with self.lock:
            rows = self.conn.execute(
                'SELECT * FROM card ORDER BY ts DESC LIMIT ?', (int(limit),)).fetchall()
            return [dict(r) for r in rows]

    def get_card(self, cid):
        with self.lock:
            row = self.conn.execute('SELECT * FROM card WHERE id=?', (cid,)).fetchone()
            return dict(row) if row else None

    # ── feedback（只增）────────────────────────────────
    def add_feedback(self, b):
        with self.lock:
            cur = self.conn.cursor()
            cur.execute(
                '''INSERT INTO feedback(id, card_id, ts, observed, note, supersedes)
                   VALUES (?,?,?,?,?,?)''',
                (b.get('id') or f"FB-{int(time.time() * 1000000)}", b.get('card_id'),
                 b.get('ts') or int(time.time() * 1000), b.get('observed'),
                 b.get('note'), b.get('supersedes')))
            self.conn.commit()

    def list_feedback(self, card_id):
        with self.lock:
            rows = self.conn.execute(
                'SELECT * FROM feedback WHERE card_id=? ORDER BY ts DESC', (card_id,)).fetchall()
            return [dict(r) for r in rows]

    # ── param_meta ─────────────────────────────────────
    def active_param_version(self):
        with self.lock:
            row = self.conn.execute(
                "SELECT * FROM param_meta WHERE status='active' ORDER BY applied_at DESC LIMIT 1"
            ).fetchone()
            return dict(row) if row else None

    def record_param(self, b):
        with self.lock:
            cur = self.conn.cursor()
            cur.execute(
                '''INSERT OR REPLACE INTO param_meta(version, sha256, applied_at, prev_version, status)
                   VALUES (?,?,?,?,?)''',
                (b.get('version'), b.get('sha256'), b.get('applied_at') or int(time.time() * 1000),
                 b.get('prev_version'), b.get('status') or 'active'))
            if (b.get('status') or 'active') == 'active':
                cur.execute(
                    "UPDATE param_meta SET status='superseded' WHERE version<>? AND status='active'",
                    (b.get('version'),))
            self.conn.commit()

    # ── export / import ────────────────────────────────
    def export_all(self):
        with self.lock:
            tables = {}
            for t in TABLES:
                tables[t] = [dict(r) for r in self.conn.execute(f'SELECT * FROM {t}').fetchall()]
            return {
                'format': 'yushi-ledger',
                'schema_version': 'schema-1',
                'exported_at': datetime.now(timezone.utc).isoformat(),
                'tables': tables,
            }

    def import_all(self, data):
        if data.get('format') != 'yushi-ledger':
            raise ValueError('不是喻式法账本文件')
        tables = data.get('tables') or {}
        with self.lock:
            cur = self.conn.cursor()
            cards = tables.get('card') or []
            for c in cards:
                if cur.execute('SELECT 1 FROM card WHERE id=?', (c.get('id'),)).fetchone():
                    raise ConflictError(f"导入冲突：卡 {c.get('id')} 已存在（账本只增不改，拒绝覆盖）")
            cur.execute('BEGIN')
            try:
                for c in cards:
                    cols = ['id', 'ts', 'module', 'pet_id', 'input_json', 'payload_json',
                            'kernel_version', 'param_version', 'schema_version', 'input_hash', 'payload_hash']
                    cur.execute(
                        f"INSERT INTO card({','.join(cols)}) VALUES ({','.join('?' * len(cols))})",
                        [c.get(k) for k in cols])
                for t in ['pet', 'feedback', 'param_meta']:
                    rows = tables.get(t) or []
                    for r in rows:
                        keys = list(r.keys())
                        cur.execute(
                            f"INSERT OR IGNORE INTO {t}({','.join(keys)}) VALUES ({','.join('?' * len(keys))})",
                            [r.get(k) for k in keys])
                for r in tables.get('meta') or []:
                    cur.execute('INSERT OR IGNORE INTO meta(key, value) VALUES (?,?)',
                                (r.get('key'), r.get('value')))
                self.conn.commit()
            except Exception:
                self.conn.rollback()
                raise


class ConflictError(Exception):
    pass


class Handler(BaseHTTPRequestHandler):
    server_version = 'YushiRefBackend/1.0'
    db: LedgerDB = None
    token: str = ''

    # ── helpers ────────────────────────────────────────
    def _send(self, code, obj=None):
        body = b'' if obj is None else json.dumps(obj, ensure_ascii=False).encode('utf-8')
        self.send_response(code)
        self.send_header('Content-Type', 'application/json; charset=utf-8')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)

    def _auth(self):
        if not self.token:
            return True
        got = self.headers.get('Authorization', '')
        if got != f'Bearer {self.token}':
            self._send(401, {'error': 'unauthorized'})
            return False
        return True

    def _body(self):
        n = int(self.headers.get('Content-Length') or 0)
        if n <= 0:
            return {}
        raw = self.rfile.read(n)
        return json.loads(raw.decode('utf-8'))

    def log_message(self, fmt, *args):  # 静默日志（测试用）
        pass

    # ── GET ────────────────────────────────────────────
    def do_GET(self):
        if not self._auth():
            return
        u = urlparse(self.path)
        p = u.path.rstrip('/') or '/'
        q = parse_qs(u.query)
        try:
            if p == '/pets':
                return self._send(200, self.db.list_pets_latest())
            if p.startswith('/pets/') and p.endswith('/latest'):
                pid = p.split('/')[2]
                r = self.db.latest_pet(pid)
                return self._send(404, {'error': 'not found'}) if r is None else self._send(200, r)
            if p == '/cards':
                limit = int((q.get('limit') or ['100'])[0])
                return self._send(200, self.db.list_cards(limit))
            if p.startswith('/cards/'):
                r = self.db.get_card(p.split('/', 2)[2])
                return self._send(404, {'error': 'not found'}) if r is None else self._send(200, r)
            if p == '/feedback':
                cid = (q.get('card_id') or [''])[0]
                return self._send(200, self.db.list_feedback(cid))
            if p == '/param_meta/active':
                r = self.db.active_param_version()
                return self._send(404, {'error': 'not found'}) if r is None else self._send(200, r)
            if p == '/export':
                return self._send(200, self.db.export_all())
            if p == '/health':
                return self._send(200, {'ok': True})
            return self._send(404, {'error': 'no such endpoint'})
        except Exception as e:  # noqa: BLE001
            return self._send(500, {'error': str(e)})

    # ── POST ───────────────────────────────────────────
    def do_POST(self):
        if not self._auth():
            return
        u = urlparse(self.path)
        p = u.path.rstrip('/') or '/'
        try:
            b = self._body()
            if p == '/pets':
                return self._send(201, self.db.add_pet(b))
            if p == '/cards':
                ok = self.db.add_card(b)
                if not ok:
                    return self._send(409, {'error': 'card exists（账本只增不改）'})
                return self._send(201, {'ok': True})
            if p == '/feedback':
                self.db.add_feedback(b)
                return self._send(201, {'ok': True})
            if p == '/param_meta':
                self.db.record_param(b)
                return self._send(201, {'ok': True})
            if p == '/import':
                self.db.import_all(b)
                return self._send(200, {'ok': True})
            return self._send(404, {'error': 'no such endpoint'})
        except ConflictError as e:
            return self._send(409, {'error': str(e)})
        except ValueError as e:
            return self._send(400, {'error': str(e)})
        except Exception as e:  # noqa: BLE001
            return self._send(500, {'error': str(e)})


def main():
    ap = argparse.ArgumentParser(description='喻式法账本参考后端（REST + SQLite）')
    ap.add_argument('--port', type=int, default=8933)
    ap.add_argument('--db', default=os.path.join(os.path.dirname(os.path.abspath(__file__)), 'yushi_ref.db'))
    ap.add_argument('--token', default='')
    args = ap.parse_args()

    if args.db != ':memory:':
        os.makedirs(os.path.dirname(os.path.abspath(args.db)), exist_ok=True)
    db = LedgerDB(args.db)
    Handler.db = db
    Handler.token = args.token or ''
    srv = ThreadingHTTPServer(('127.0.0.1', args.port), Handler)
    port = srv.server_address[1]
    print(f'LISTENING {port}', flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        srv.server_close()
        db.close()


if __name__ == '__main__':
    main()
