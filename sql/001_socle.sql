-- Lot 1 : profils, fichier des personnes, traces, horloges, journal

CREATE TABLE IF NOT EXISTS forensic_profiles (
  citizen_id  VARCHAR(64) PRIMARY KEY,
  dna         CHAR(10) NOT NULL UNIQUE,
  print       CHAR(10) NOT NULL UNIQUE,
  created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS forensic_registry (
  id            INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  citizen_id    VARCHAR(64) NOT NULL,
  kind          ENUM('dna','print') NOT NULL,
  display_name  VARCHAR(100) NOT NULL,
  created_by    VARCHAR(64) NOT NULL,
  created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  revoked_at    TIMESTAMP NULL,
  UNIQUE KEY uq_person_kind (citizen_id, kind),
  FOREIGN KEY (citizen_id) REFERENCES forensic_profiles (citizen_id)
);

CREATE TABLE IF NOT EXISTS forensic_traces (
  id                CHAR(16) PRIMARY KEY,
  kind              ENUM('blood','print','casing') NOT NULL,
  citizen_id        VARCHAR(64) NULL,
  support           ENUM('ground','vehicle','item') NOT NULL,
  support_ref       VARCHAR(64) NULL,
  zone              VARCHAR(24) NULL,
  x                 DOUBLE NULL,
  y                 DOUBLE NULL,
  z                 DOUBLE NULL,
  bucket            INT NOT NULL DEFAULT 0,
  initial_quality   DOUBLE NOT NULL,
  clock             VARCHAR(24) NOT NULL,
  clock_at_deposit  DOUBLE NOT NULL,
  marker_order      CHAR(10) NULL,
  wiped             BOOLEAN NOT NULL DEFAULT FALSE,
  payload           LONGTEXT NULL,
  created_at        TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  KEY idx_support (support, support_ref)
);

CREATE TABLE IF NOT EXISTS forensic_clocks (
  name   VARCHAR(24) PRIMARY KEY,
  value  DOUBLE NOT NULL
);

CREATE TABLE IF NOT EXISTS forensic_audit (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  action      VARCHAR(40) NOT NULL,
  actor       VARCHAR(64) NULL,
  target      VARCHAR(64) NULL,
  data        LONGTEXT NULL,
  created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  KEY idx_created (created_at),
  KEY idx_actor (actor)
);
