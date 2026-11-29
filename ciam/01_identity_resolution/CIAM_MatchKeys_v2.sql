SELECT DISTINCT
    src.consumer_id,
    LOWER(LTRIM(RTRIM(src.email))) AS Match_Key
FROM (
    SELECT consumer_id, email FROM LEGACY_profile
    UNION ALL
    SELECT consumer_id, email FROM profile
) src
WHERE src.consumer_id IS NOT NULL
  AND src.email IS NOT NULL
  AND LTRIM(RTRIM(src.email)) <> ''
  AND src.email LIKE '%_@_%._%'
