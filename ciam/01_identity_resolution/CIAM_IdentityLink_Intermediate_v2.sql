SELECT
    il.consumer_id,
    ag.unified_consumer_id,
    COALESCE(il.unified_Date, GETDATE()) AS unified_Date
FROM (
    SELECT
        consumer_id,
        MIN(unified_Date) AS unified_Date
    FROM CIAM_IdentityLink
    GROUP BY consumer_id
) il
JOIN CIAM_MergedIdentities mi
    ON il.consumer_id = mi.consumer_id
JOIN CIAM_AllGroups ag
    ON mi.computed_group = ag.computed_group
