-- Row filter: phi_readers see everything; care coordinators see their borough only.
-- Group naming convention: care_region_bronx, care_region_brooklyn, care_region_manhattan,
-- care_region_queens, care_region_staten_island.

CREATE OR REPLACE FUNCTION health_${env}.governance.borough_filter(borough STRING)
RETURNS BOOLEAN
COMMENT 'Row filter scoping patient-level rows to the caller''s care region.'
RETURN is_account_group_member('phi_readers')
    OR is_account_group_member(concat('care_region_', lower(replace(borough, ' ', '_'))));
