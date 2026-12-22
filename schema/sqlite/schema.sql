-- 喻式法账本 · SQLite 建表（与 app/lib/data/sqlite_ledger_store.dart 的 DDL 一致）
-- 纪律：pet 只增（rev 递增）；card 只增（同 id 主键冲突）；feedback 只增（supersedes 链）
PRAGMA foreign_keys = ON;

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
