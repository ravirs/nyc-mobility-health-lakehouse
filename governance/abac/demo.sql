-- ABAC demo: a brand-new table gets masked with no per-table mask statement.
-- Run after governance/abac/policies.sql. Remove yourself from phi_readers to see the effect.

CREATE OR REPLACE TABLE health_${env}.bronze.abac_demo_new_feed (
  patient_name STRING COMMENT 'Synthetic',
  phone        STRING COMMENT 'Synthetic',
  borough      STRING
);
INSERT INTO health_${env}.bronze.abac_demo_new_feed VALUES
  ('Ana Garcia', '555-0101', 'Bronx'),
  ('Omar Khan',  '555-0102', 'Queens');

-- Classify the new columns. This is the only governance step a producer has to take.
SET TAG ON COLUMN health_${env}.bronze.abac_demo_new_feed.patient_name phi = direct_identifier;
SET TAG ON COLUMN health_${env}.bronze.abac_demo_new_feed.phone phi = direct_identifier;

-- Expect ***REDACTED*** unless you are in phi_readers.
SELECT * FROM health_${env}.bronze.abac_demo_new_feed;
