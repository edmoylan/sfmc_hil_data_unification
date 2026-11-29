SELECT
   mi.computed_group AS computed_group,
   MIN(il.unified_consumer_id) AS existing_unified_consumer_id,
   MIN(il.unified_Date) AS unified_Date
FROM CIAM_MergedIdentities mi
LEFT JOIN CIAM_Identitylink il
   ON mi.consumer_id = il.consumer_id
GROUP BY mi.computed_group
