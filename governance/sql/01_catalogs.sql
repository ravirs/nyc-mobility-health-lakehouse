-- Foundation: catalogs, schemas and landing volumes for every domain.
-- Prefer terraform/workspace for this; the SQL exists so Free Edition users can start without Terraform.
-- ${env} is substituted by apply_governance.py.

CREATE CATALOG IF NOT EXISTS mobility_${env} COMMENT 'Mobility domain: NYC TLC trips, zones, weather. Owner: mobility_engineers.';
CREATE CATALOG IF NOT EXISTS health_${env}   COMMENT 'Health domain: synthetic patients, encounters, NEMT rides. RESTRICTED. Owner: health_engineers.';
CREATE CATALOG IF NOT EXISTS exchange_${env} COMMENT 'Cross-domain data products. Privacy-safe aggregates only.';
CREATE CATALOG IF NOT EXISTS ops_${env}      COMMENT 'Platform operations: audit, lineage and cost views.';

CREATE SCHEMA IF NOT EXISTS mobility_${env}.landing;
CREATE SCHEMA IF NOT EXISTS mobility_${env}.bronze;
CREATE SCHEMA IF NOT EXISTS mobility_${env}.silver;
CREATE SCHEMA IF NOT EXISTS mobility_${env}.gold;
CREATE VOLUME IF NOT EXISTS mobility_${env}.landing.raw COMMENT 'Immutable raw files from TLC and zone lookups.';

CREATE SCHEMA IF NOT EXISTS health_${env}.landing;
CREATE SCHEMA IF NOT EXISTS health_${env}.bronze;
CREATE SCHEMA IF NOT EXISTS health_${env}.silver;
CREATE SCHEMA IF NOT EXISTS health_${env}.gold;
CREATE SCHEMA IF NOT EXISTS health_${env}.governance COMMENT 'Mask and row filter functions for the health domain.';
CREATE SCHEMA IF NOT EXISTS health_${env}.ml;
CREATE VOLUME IF NOT EXISTS health_${env}.landing.raw COMMENT 'Immutable raw synthetic health files.';

CREATE SCHEMA IF NOT EXISTS exchange_${env}.products;

CREATE SCHEMA IF NOT EXISTS ops_${env}.audit;
CREATE SCHEMA IF NOT EXISTS ops_${env}.cost;

ALTER CATALOG mobility_${env} SET TAGS ('data_domain' = 'mobility', 'data_owner' = 'mobility_engineers', 'sensitivity' = 'public');
ALTER CATALOG health_${env}   SET TAGS ('data_domain' = 'health', 'data_owner' = 'health_engineers', 'sensitivity' = 'restricted');
ALTER CATALOG exchange_${env} SET TAGS ('data_domain' = 'exchange', 'data_owner' = 'health_engineers', 'sensitivity' = 'internal');
ALTER CATALOG ops_${env}      SET TAGS ('data_domain' = 'ops', 'data_owner' = 'platform_admins', 'sensitivity' = 'confidential');
