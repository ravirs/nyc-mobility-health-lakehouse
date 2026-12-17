-- Postgres DDL for the Access Ops write-back table (run in the Lakebase SQL editor).
CREATE SCHEMA IF NOT EXISTS serving;

CREATE TABLE IF NOT EXISTS serving.coordinator_notes (
  note_id      BIGSERIAL PRIMARY KEY,
  ride_id      TEXT        NOT NULL,
  author       TEXT        NOT NULL,
  note         TEXT        NOT NULL CHECK (length(note) <= 2000),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS coordinator_notes_ride_idx ON serving.coordinator_notes (ride_id);
