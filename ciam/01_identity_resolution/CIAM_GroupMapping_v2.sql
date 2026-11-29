SELECT
    r.computed_group,
    r.unified_consumer_id AS existing_unified_consumer_id,
    r.unified_Date
FROM (
    SELECT
        c.computed_group,
        c.unified_consumer_id,
        c.unified_Date,
        ROW_NUMBER() OVER (
            PARTITION BY c.computed_group
            ORDER BY c.member_count DESC, c.unified_Date ASC, c.unified_consumer_id ASC
        ) AS group_rank,
        ROW_NUMBER() OVER (
            PARTITION BY c.unified_consumer_id
            ORDER BY c.member_count DESC, c.unified_Date ASC, c.computed_group ASC
        ) AS key_rank
    FROM (
        SELECT
            mi.computed_group,
            il.unified_consumer_id,
            MIN(il.unified_Date) AS unified_Date,
            COUNT(DISTINCT mi.consumer_id) AS member_count
        FROM CIAM_MergedIdentities mi
        JOIN CIAM_IdentityLink il
            ON mi.consumer_id = il.consumer_id
        GROUP BY mi.computed_group, il.unified_consumer_id
    ) c
) r
WHERE r.group_rank = 1
  AND r.key_rank = 1
