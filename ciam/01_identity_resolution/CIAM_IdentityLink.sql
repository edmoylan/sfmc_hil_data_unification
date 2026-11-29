SELECT 
    consumer_id, 
    unified_consumer_id, 
    unified_Date 
FROM CIAM_IdentityLink_Intermediate
UNION
SELECT
    mi.consumer_id,
    ag.unified_consumer_id,
    ag.unified_Date
FROM CIAM_MergedIdentities mi
JOIN CIAM_AllGroups ag
    ON mi.computed_group = ag.computed_group
LEFT JOIN CIAM_IdentityLink_Intermediate ili
    ON mi.consumer_id = ili.consumer_id
WHERE ili.consumer_id IS NULL
