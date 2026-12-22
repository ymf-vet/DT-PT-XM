-- 喻式法账本 · MySQL 8 / MariaDB 建表（utf8mb4，InnoDB）
-- 与 schema/sqlite/schema.sql 同字段；仅类型/自增方言不同。
-- 说明：时间统一用毫秒整数 BIGINT，不依赖日期类型（三库一致）。
CREATE DATABASE IF NOT EXISTS yushi DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE yushi;

CREATE TABLE IF NOT EXISTS pet (
  id         BIGINT  NOT NULL,
  rev        INT     NOT NULL,
  name       VARCHAR(128),
  species    VARCHAR(16)  NOT NULL,
  z_cluster  VARCHAR(16)  NOT NULL,
  breed      VARCHAR(128),
  weight_kg  DOUBLE,
  age_months INT,
  neutered   TINYINT(1)   NOT NULL DEFAULT 0,
  conditions TEXT,
  food       TEXT,
  created_at BIGINT       NOT NULL,
  PRIMARY KEY (id, rev)
) ENGINE=InnoDB;

-- 若 id 需要库侧生成，可用：id BIGINT NOT NULL AUTO_INCREMENT（配合 UNIQUE KEY）
-- 当前接口由服务端算 id（MAX(id)+1），保持三库语义一致。

CREATE TABLE IF NOT EXISTS card (
  id             VARCHAR(64)  NOT NULL PRIMARY KEY,
  ts             BIGINT       NOT NULL,
  module         VARCHAR(8)   NOT NULL,
  pet_id         BIGINT,
  input_json     LONGTEXT     NOT NULL,
  payload_json   LONGTEXT     NOT NULL,
  kernel_version VARCHAR(32)  NOT NULL,
  param_version  VARCHAR(32)  NOT NULL,
  schema_version VARCHAR(32)  NOT NULL,
  input_hash     CHAR(64)     NOT NULL,
  payload_hash   CHAR(64)     NOT NULL
) ENGINE=InnoDB;
CREATE INDEX idx_card_ts     ON card(ts);
CREATE INDEX idx_card_module ON card(module, ts);

CREATE TABLE IF NOT EXISTS feedback (
  id         VARCHAR(48)  NOT NULL PRIMARY KEY,
  card_id    VARCHAR(64)  NOT NULL,
  ts         BIGINT       NOT NULL,
  observed   TEXT         NOT NULL,
  note       TEXT,
  supersedes VARCHAR(48)
) ENGINE=InnoDB;
CREATE INDEX idx_feedback_card ON feedback(card_id, ts);

CREATE TABLE IF NOT EXISTS param_meta (
  version      VARCHAR(32) NOT NULL PRIMARY KEY,
  sha256       CHAR(64)    NOT NULL,
  applied_at   BIGINT      NOT NULL,
  prev_version VARCHAR(32),
  status       VARCHAR(16) NOT NULL DEFAULT 'active'
) ENGINE=InnoDB;

-- MySQL/RDS 里 meta 不是保留字，但为免歧义用 kv_meta；服务端映射时把表名对上即可
CREATE TABLE IF NOT EXISTS kv_meta (
  `key`   VARCHAR(64)  NOT NULL PRIMARY KEY,
  `value` VARCHAR(256) NOT NULL
) ENGINE=InnoDB;

INSERT IGNORE INTO kv_meta(`key`, `value`) VALUES ('schema_version', 'schema-1');
INSERT IGNORE INTO kv_meta(`key`, `value`) VALUES ('kernel_version', 'kernel-0.3.0');
