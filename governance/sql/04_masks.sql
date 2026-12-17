-- Column mask functions. Unmasked only for members of phi_readers.

CREATE OR REPLACE FUNCTION health_${env}.governance.mask_direct_identifier(v STRING)
RETURNS STRING
COMMENT 'Redacts HIPAA direct identifiers unless the caller is in phi_readers.'
RETURN CASE WHEN is_account_group_member('phi_readers') THEN v ELSE '***REDACTED***' END;

CREATE OR REPLACE FUNCTION health_${env}.governance.mask_birthdate(v STRING)
RETURNS STRING
COMMENT 'Generalizes date of birth to the year (Safe Harbor) unless the caller is in phi_readers.'
RETURN CASE WHEN is_account_group_member('phi_readers') THEN v ELSE substr(v, 1, 4) END;
