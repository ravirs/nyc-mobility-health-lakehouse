-- Phase 3: attribute-based access control (ABAC).
-- One policy per rule, scoped to the whole catalog and matched by tag, instead of one
-- mask per column per table. New tables that carry the tags are protected automatically.
--
-- Prerequisites: create governed tags `phi` and `sensitivity` (Catalog > Govern > Governed tags)
-- and check the current syntax at https://docs.databricks.com/aws/en/data-governance/unity-catalog/abac/
-- ABAC is newer than row filters/masks; if it is unavailable in your workspace, the classic
-- controls in governance/sql/04_masks.sql and 05_row_filters.sql still protect the data.

CREATE OR REPLACE POLICY mask_phi_direct_identifiers
ON CATALOG health_${env}
COMMENT 'Mask every column tagged phi=direct_identifier, in every table of the health catalog.'
COLUMN MASK health_${env}.governance.mask_direct_identifier
TO `account users`
EXCEPT `phi_readers`
FOR TABLES
MATCH COLUMNS has_tag_value('phi', 'direct_identifier') AS col
ON COLUMN col;

CREATE OR REPLACE POLICY mask_phi_quasi_identifiers
ON CATALOG health_${env}
COMMENT 'Generalize quasi-identifiers (e.g. birth date to year).'
COLUMN MASK health_${env}.governance.mask_birthdate
TO `account users`
EXCEPT `phi_readers`
FOR TABLES
MATCH COLUMNS has_tag_value('phi', 'quasi_identifier') AS col
ON COLUMN col;
