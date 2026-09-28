-- Waitlist sign-ups from the landing page (Cloudflare D1: saybol-waitlist).
CREATE TABLE IF NOT EXISTS waitlist (
  email TEXT PRIMARY KEY,
  ref TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);
