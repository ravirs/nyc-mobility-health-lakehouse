-- Delta Sharing: publish exchange data products to an external research partner.
-- Only privacy-safe, k-anonymous products are shareable (ADR-0003). Nothing from health_* is ever added.

CREATE SHARE IF NOT EXISTS nyc_care_access_${env}
COMMENT 'NYC care-access data products (zone-level, k >= 11). Contracts: contracts/*.yml';

ALTER SHARE nyc_care_access_${env} ADD MATERIALIZED VIEW exchange_${env}.products.zone_access_metrics
  COMMENT 'Travel time from each taxi zone to the nearest facility, by hour of day';
ALTER SHARE nyc_care_access_${env} ADD MATERIALIZED VIEW exchange_${env}.products.nemt_on_time_by_zone
  COMMENT 'NEMT punctuality by zone and month, small cells suppressed';

-- The recipient needs external Delta Sharing enabled on the metastore
-- (Catalog > Delta Sharing > settings). Run the statements below once it is.
-- Open-sharing recipient (bearer token). For a Databricks partner use: USING ID '<sharing identifier>'.
CREATE RECIPIENT IF NOT EXISTS research_partner_${env}
COMMENT 'Example external research partner (open sharing).';

GRANT SELECT ON SHARE nyc_care_access_${env} TO RECIPIENT research_partner_${env};

SHOW ALL IN SHARE nyc_care_access_${env};
