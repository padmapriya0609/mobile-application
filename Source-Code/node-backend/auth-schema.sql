ALTER TABLE parents
  ADD COLUMN reset_token_hash CHAR(64) NULL,
  ADD COLUMN reset_token_expires_at DATETIME NULL;

CREATE TABLE IF NOT EXISTS auth_sessions (
  jti CHAR(64) NOT NULL PRIMARY KEY,
  parent_id BIGINT UNSIGNED NOT NULL,
  expires_at DATETIME NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_auth_sessions_parent
    FOREIGN KEY (parent_id) REFERENCES parents(id)
    ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
