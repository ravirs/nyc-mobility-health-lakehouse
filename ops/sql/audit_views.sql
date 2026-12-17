-- Audit, lineage and cost views over Unity Catalog system tables.
-- System tables must be enabled (Catalog > system). If they are not available in your
-- Free Edition workspace, these fail gracefully and are documented as a trial feature.

CREATE OR REPLACE VIEW ops_${env}.audit.phi_access_log
COMMENT 'Who accessed restricted health tables, when, from where. Source: system.access.audit.'
AS SELECT
  a.event_time,
  a.user_identity.email               AS principal,
  a.action_name,
  a.request_params.full_name_arg      AS table_name,
  a.source_ip_address,
  a.response.status_code              AS status_code
FROM system.access.audit a
WHERE a.service_name = 'unityCatalog'
  AND a.action_name IN ('getTable', 'generateTemporaryTableCredential')
  AND a.request_params.full_name_arg LIKE 'health_${env}.%'
  AND a.event_date >= current_date() - INTERVAL 90 DAYS;

CREATE OR REPLACE VIEW ops_${env}.audit.exchange_lineage
COMMENT 'Upstream tables feeding each exchange data product. Source: system.access.table_lineage.'
AS SELECT DISTINCT
  target_table_full_name AS product,
  source_table_full_name AS upstream_table,
  max(event_time) OVER (PARTITION BY target_table_full_name, source_table_full_name) AS last_seen
FROM system.access.table_lineage
WHERE target_table_full_name LIKE 'exchange_${env}.%'
  AND source_table_full_name IS NOT NULL;

CREATE OR REPLACE VIEW ops_${env}.cost.usage_by_domain
COMMENT 'DBUs by day and data_domain tag (set on every pipeline and job in the bundle).'
AS SELECT
  usage_date,
  coalesce(custom_tags['data_domain'], 'untagged') AS data_domain,
  sku_name,
  sum(usage_quantity)                              AS dbus
FROM system.billing.usage
WHERE usage_date >= current_date() - INTERVAL 90 DAYS
GROUP BY ALL;
