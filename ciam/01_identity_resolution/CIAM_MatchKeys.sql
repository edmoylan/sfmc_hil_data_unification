SELECT
    consumer_id,
    email AS Match_Key
FROM LEGACY_profile
UNION
SELECT
    consumer_id,
    email AS Match_Key
FROM profile