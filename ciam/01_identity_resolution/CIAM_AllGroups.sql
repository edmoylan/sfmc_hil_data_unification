SELECT
   dg.computed_group,
   COALESCE(
       gm.existing_unified_consumer_id,
       CAST(NEWID() AS VARCHAR(36))
   ) AS unified_consumer_id,
   COALESCE(
       gm.unified_Date,
       GETDATE()
   ) AS date_added
FROM CIAM_DistinctGroups dg
LEFT JOIN CIAM_GroupMapping gm
   ON dg.computed_group = gm.computed_group