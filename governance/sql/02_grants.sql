-- Least-privilege grants, to groups only. Create the groups first (docs/setup/free-edition.md).
-- Producers own their domain; consumers only see gold (mobility) and exchange products.

GRANT USE CATALOG, USE SCHEMA, SELECT, MODIFY, CREATE TABLE, CREATE MATERIALIZED VIEW, CREATE FUNCTION, READ VOLUME, WRITE VOLUME
  ON CATALOG mobility_${env} TO `mobility_engineers`;
GRANT USE CATALOG, USE SCHEMA, SELECT, MODIFY, CREATE TABLE, CREATE MATERIALIZED VIEW, CREATE FUNCTION, READ VOLUME, WRITE VOLUME
  ON CATALOG health_${env} TO `health_engineers`;
GRANT USE CATALOG, USE SCHEMA, SELECT, MODIFY, CREATE TABLE, CREATE MATERIALIZED VIEW
  ON CATALOG exchange_${env} TO `health_engineers`;

-- Analysts: mobility gold + all exchange products. No grant of any kind on health_*.
GRANT USE CATALOG ON CATALOG mobility_${env} TO `analysts`;
GRANT USE SCHEMA, SELECT ON SCHEMA mobility_${env}.gold TO `analysts`;
GRANT USE CATALOG, USE SCHEMA, SELECT ON CATALOG exchange_${env} TO `analysts`;

-- Care coordinators: health gold, row-filtered by borough, masked unless in phi_readers.
GRANT USE CATALOG ON CATALOG health_${env} TO `care_coordinators`;
GRANT USE SCHEMA, SELECT ON SCHEMA health_${env}.gold TO `care_coordinators`;
GRANT USE SCHEMA, SELECT ON SCHEMA health_${env}.silver TO `care_coordinators`;
GRANT USE SCHEMA, EXECUTE ON SCHEMA health_${env}.governance TO `account users`;

-- Auditors: ops only.
GRANT USE CATALOG, USE SCHEMA, SELECT ON CATALOG ops_${env} TO `auditors`;
