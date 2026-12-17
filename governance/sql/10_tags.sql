-- Classification tags on pipeline-created tables (run after the first pipeline update).
-- These tags drive ABAC policies (governance/abac/policies.sql) and the audit views (ops/sql).

SET TAG ON TABLE health_${env}.bronze.patients_raw sensitivity = restricted;
SET TAG ON TABLE health_${env}.bronze.encounters_raw sensitivity = restricted;
SET TAG ON TABLE health_${env}.bronze.nemt_rides_raw sensitivity = restricted;
SET TAG ON TABLE health_${env}.silver.patients sensitivity = restricted;
SET TAG ON TABLE health_${env}.silver.encounters sensitivity = restricted;
SET TAG ON TABLE health_${env}.silver.nemt_rides sensitivity = restricted;
SET TAG ON TABLE health_${env}.gold.fct_nemt_rides sensitivity = restricted;

SET TAG ON COLUMN health_${env}.silver.patients.first_name phi = direct_identifier;
SET TAG ON COLUMN health_${env}.silver.patients.last_name  phi = direct_identifier;
SET TAG ON COLUMN health_${env}.silver.patients.ssn        phi = direct_identifier;
SET TAG ON COLUMN health_${env}.silver.patients.address    phi = direct_identifier;
SET TAG ON COLUMN health_${env}.silver.patients.birth_date phi = quasi_identifier;
SET TAG ON COLUMN health_${env}.silver.patients.gender     phi = quasi_identifier;
SET TAG ON COLUMN health_${env}.bronze.patients_raw.SSN     phi = direct_identifier;
SET TAG ON COLUMN health_${env}.bronze.patients_raw.FIRST   phi = direct_identifier;
SET TAG ON COLUMN health_${env}.bronze.patients_raw.LAST    phi = direct_identifier;
SET TAG ON COLUMN health_${env}.bronze.patients_raw.ADDRESS phi = direct_identifier;

SET TAG ON TABLE exchange_${env}.products.zone_access_metrics quality_tier = certified;
SET TAG ON TABLE exchange_${env}.products.nemt_on_time_by_zone quality_tier = certified;
SET TAG ON TABLE mobility_${env}.silver.trips retention_days = `1095`;
