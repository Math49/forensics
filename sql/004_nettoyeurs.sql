-- Lot 5 : résidu chimique, contrats de nettoyage et ventes du fournisseur

ALTER TABLE forensic_traces MODIFY kind ENUM('blood','print','casing','chemical') NOT NULL;

CREATE TABLE IF NOT EXISTS forensic_contracts (
  id           INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  client       VARCHAR(64) NOT NULL,
  street       VARCHAR(80) NOT NULL,
  x            FLOAT NOT NULL,
  y            FLOAT NOT NULL,
  z            FLOAT NOT NULL,
  details      VARCHAR(400) NOT NULL,
  price        INT UNSIGNED NOT NULL,
  price_by     VARCHAR(8) NOT NULL,
  negotiator   VARCHAR(64) NULL,
  status       VARCHAR(12) NOT NULL,
  team         LONGTEXT NOT NULL,
  due          LONGTEXT NOT NULL,
  created_at   INT UNSIGNED NOT NULL,
  accepted_at  INT UNSIGNED NULL,
  closed_at    INT UNSIGNED NULL,
  KEY idx_status (status)
);

CREATE TABLE IF NOT EXISTS forensic_supplies (
  id           INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  lot          VARCHAR(12) NOT NULL UNIQUE,
  product      VARCHAR(40) NOT NULL,
  buyer        VARCHAR(64) NOT NULL,
  week         INT UNSIGNED NOT NULL,
  sold_at      INT UNSIGNED NOT NULL,
  KEY idx_week (week)
);
