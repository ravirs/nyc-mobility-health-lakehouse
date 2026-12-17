-- Least-privilege grants for the Access Ops app's service principal (its Postgres role = its client ID).
-- Run: python lakebase/apply_schema.py lakebase/grant_app.sql --app-role <app service principal client id>
GRANT USAGE ON SCHEMA serving TO "${app_role}";
GRANT SELECT ON serving.nemt_rides, serving.zone_access_metrics TO "${app_role}";
GRANT SELECT, INSERT ON serving.coordinator_notes TO "${app_role}";
GRANT USAGE ON SEQUENCE serving.coordinator_notes_note_id_seq TO "${app_role}";
