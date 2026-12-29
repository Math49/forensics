-- Lot 6 : scènes et dernière visite de chaque personnage, pour mesurer l'équilibrage

CREATE TABLE IF NOT EXISTS forensic_scenes (
  id          INT UNSIGNED PRIMARY KEY,
  x           DOUBLE NOT NULL,
  y           DOUBLE NOT NULL,
  z           DOUBLE NOT NULL,
  bucket      INT NOT NULL DEFAULT 0,
  opened_at   INT UNSIGNED NOT NULL,
  last_at     INT UNSIGNED NOT NULL,
  visited_at  INT UNSIGNED NULL,
  cleaned_at  INT UNSIGNED NULL,
  suspects    SMALLINT UNSIGNED NULL,
  analyses    SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  work        INT UNSIGNED NOT NULL DEFAULT 0,
  KEY idx_opened (opened_at)
);

ALTER TABLE forensic_traces ADD COLUMN IF NOT EXISTS scene INT UNSIGNED NULL;
ALTER TABLE forensic_samples ADD COLUMN IF NOT EXISTS scene INT UNSIGNED NULL;
ALTER TABLE forensic_profiles ADD COLUMN IF NOT EXISTS last_seen INT UNSIGNED NULL;
