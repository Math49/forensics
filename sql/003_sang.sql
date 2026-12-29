-- Lot 3 : code d'analyse du sang, tubes et recherches du SAMD

ALTER TABLE forensic_analyses ADD COLUMN IF NOT EXISTS code CHAR(6) NULL UNIQUE;

CREATE TABLE IF NOT EXISTS forensic_tubes (
  id           INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  tube_number  VARCHAR(20) NULL UNIQUE,
  citizen_id   VARCHAR(64) NOT NULL,
  person       LONGTEXT NOT NULL,
  medic        VARCHAR(64) NOT NULL,
  medic_name   VARCHAR(100) NOT NULL,
  registered   BOOLEAN NOT NULL DEFAULT FALSE,
  created_at   TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS forensic_samd_requests (
  id             INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  report_number  VARCHAR(20) NULL UNIQUE,
  analysis_id    INT UNSIGNED NOT NULL,
  code           CHAR(6) NOT NULL,
  medic          VARCHAR(64) NOT NULL,
  medic_name     VARCHAR(100) NOT NULL,
  original       LONGTEXT NOT NULL,
  removed        LONGTEXT NULL,
  created_at     TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  printed_at     TIMESTAMP NULL,
  KEY idx_analysis (analysis_id),
  FOREIGN KEY (analysis_id) REFERENCES forensic_analyses (id)
);
