CREATE TABLE IF NOT EXISTS admin_accounts (
  id SMALLINT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  username VARCHAR(100) NOT NULL UNIQUE,
  email VARCHAR(254) NOT NULL,
  password_hash TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE admin_accounts OWNER TO project_raa_migrator;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE admin_accounts TO project_raa_app;
