SELECT
    src.consumer_id,
    CASE
        WHEN src.email IS NULL
          OR LTRIM(RTRIM(src.email)) = ''
          OR src.email NOT LIKE '%_@_%._%'
        THEN 'noemail:' + src.consumer_id
        ELSE LOWER(LTRIM(RTRIM(src.email)))
    END AS Match_Key
FROM (
    SELECT consumer_id, email FROM LEGACY_profile
    UNION ALL
    SELECT consumer_id, email FROM profile
) src
WHERE src.consumer_id IS NOT NULL
