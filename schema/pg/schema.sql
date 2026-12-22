-- 喻式法账本 · PostgreSQL 建表
-- 与 schema/sqlite/schema.sql 同字段；BIGSERIAL 仅作 id 备选，当前接口由服务端算 id。
CREATE TABLE IF NOT EXISTS pet (
  id          BIGINT  NOT NULL,
  rev         INTEGER NOT NULL,
  name        TEXT,
  species     TEXT    NOT NULL,
  z_cluster   TEXT    NOT NULL,
  breed       TEXT,
  weight_kg   DOUBLE PRECISION,
  age_months  INTEGER,
  neutered    BOOLEAN NOT NULL DEFAULT FALSE,
  conditions  TEXT,
  food        TEXT,
  created_at  BIGINT  NOT NULL,
  PRIMARY KEY (id, rev)
);

CREATE TABLE IF NOT EXISTS card (
  id             TEXT PRIMARY KEY,
  ts             BIGINT NOT NULL,
  module         TEXT   NOT NULL,
  pet_id         BIGINT,
  input_json     TEXT   NOT NULL,
  payload_json   TEXT   NOT NULL,
  kernel_version TEXT   NOT NULL,
  param_version  TEXT   NOT NULL,
  schema_version TEXT   NOT NULL,
  input_hash     CHAR(64) NOT NULL,
  payload_hash   CHAR(64) NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_card_ts     ON card(ts);
CREATE INDEX IF NOT EXISTS idx_card_module ON card(module, ts);

CREATE TABLE IF NOT EXISTS feedback (
  id         TEXT PRIMARY KEY,
  card_id    TEXT   NOT NULL,
  ts         BIGINT NOT NULL,
  observed   TEXT   NOT NULL,
  note       TEXT,
  supersedes TEXT
);
CREATE INDEX IF NOT EXISTS idx_feedback_card ON feedback(card_id, ts);

CREATE TABLE IF NOT EXISTS param_meta (
  version      TEXT PRIMARY KEY,
  sha256       CHAR(64) NOT NULL,
  applied_at   BIGINT NOT NULL,
  prev_version TEXT,
  status       TEXT NOT NULL DEFAULT 'active'
);

CREATE TABLE IF NOT EXISTS meta (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

INSERT INTO meta(key, value) VALUES ('schema_version', 'schema-1') ON CONFLICT (key) DO NOTHING;
INSERT INTO meta(key, value) VALUES ('kernel_version', 'kernel-0.3.0') ON CONFLICT (key) DO NOTHING;
