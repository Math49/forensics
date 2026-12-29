-- Lot 2 : fiches, scellés, analyses, postes

ALTER TABLE forensic_registry
  ADD COLUMN IF NOT EXISTS birthdate VARCHAR(20) NULL,
  ADD COLUMN IF NOT EXISTS height VARCHAR(10) NULL,
  ADD COLUMN IF NOT EXISTS phone VARCHAR(30) NULL,
  ADD COLUMN IF NOT EXISTS photo MEDIUMTEXT NULL;

CREATE TABLE IF NOT EXISTS forensic_samples (
  id               INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  seal_number      VARCHAR(20) NULL UNIQUE,
  kind             ENUM('blood','print','casing') NOT NULL,
  citizen_id       VARCHAR(64) NULL,
  markers          CHAR(10) NULL,
  quality          TINYINT UNSIGNED NOT NULL,
  origin           VARCHAR(120) NOT NULL,
  contaminated_by  VARCHAR(100) NULL,
  payload          LONGTEXT NULL,
  case_ref         VARCHAR(40) NULL,
  collected_by     VARCHAR(64) NOT NULL,
  collector_name   VARCHAR(100) NOT NULL,
  collected_at     TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  state            ENUM('sealed','analysing','analysed','destroyed') NOT NULL DEFAULT 'sealed'
);

CREATE TABLE IF NOT EXISTS forensic_custody (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  seal_number VARCHAR(20) NOT NULL,
  actor       VARCHAR(64) NULL,
  actor_name  VARCHAR(100) NULL,
  action      VARCHAR(120) NOT NULL,
  created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  KEY idx_seal (seal_number)
);

CREATE TABLE IF NOT EXISTS forensic_analyses (
  id             INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  report_number  VARCHAR(20) NULL UNIQUE,
  sample_id      INT UNSIGNED NOT NULL,
  station_id     INT UNSIGNED NOT NULL,
  state          ENUM('running','done') NOT NULL DEFAULT 'running',
  lost           TINYINT UNSIGNED NOT NULL DEFAULT 0,
  started_by     VARCHAR(64) NOT NULL,
  officer_name   VARCHAR(100) NOT NULL,
  ready_at       BIGINT NOT NULL,
  result         LONGTEXT NULL,
  created_at     TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_sample (sample_id),
  KEY idx_state (state),
  FOREIGN KEY (sample_id) REFERENCES forensic_samples (id)
);

CREATE TABLE IF NOT EXISTS forensic_stations (
  id    INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  kind  VARCHAR(16) NOT NULL,
  x     DOUBLE NOT NULL,
  y     DOUBLE NOT NULL,
  z     DOUBLE NOT NULL,
  h     DOUBLE NOT NULL
);
