SELECT
    LOWER(
        CONVERT(
            NVARCHAR(MAX),
            HASHBYTES('SHA2_256',
                CONVERT(varchar(254), u.campaign + '_' + u.data_sub_campaign)
                )
        ,2)
    ) AS Campaign_Key,
    u.Brand_Code,
    COUNT(DISTINCT CASE WHEN o.Unified_Consumer_Key IS NOT NULL THEN f.unified_consumer_id END) AS Volume_OptIn_WithBounces_New
FROM (
    SELECT interaction_id, campaign, data_sub_campaign, 'B0235' AS Brand_Code
    FROM interaction_moretti_experience
    UNION ALL
    SELECT interaction_id, campaign, data_sub_campaign, 'B0001' AS Brand_Code
    FROM interaction_uncapped
    UNION ALL
    SELECT interaction_id, campaign, data_sub_campaign, 'B0001' AS Brand_Code
    FROM interaction_greenlight
    UNION ALL
    SELECT interaction_id, campaign, data_sub_campaign, 'B0286' AS Brand_Code
    FROM interaction_coors_2026
) u
LEFT JOIN (
    SELECT r.interaction_id, r.unified_consumer_id
    FROM (
        SELECT
            ui.interaction_id,
            ui.unified_consumer_id,
            ROW_NUMBER() OVER (
                PARTITION BY ui.unified_consumer_id, ui.Brand_Code
                ORDER BY COALESCE(ui.interaction_time, ui.created_time) ASC, ui.interaction_id
            ) AS RowNum
        FROM (
            SELECT interaction_id, unified_consumer_id, interaction_time, created_time, 'B0001' AS Brand_Code
            FROM UNIFIED_interaction_heineken
            UNION ALL
            SELECT interaction_id, unified_consumer_id, interaction_time, created_time, 'B0235' AS Brand_Code
            FROM UNIFIED_interaction_birramoretti
            UNION ALL
            SELECT interaction_id, unified_consumer_id, interaction_time, created_time, 'B0286' AS Brand_Code
            FROM UNIFIED_interaction_coors
        ) ui
    ) r
    WHERE r.RowNum = 1
) f
    ON f.interaction_id = u.interaction_id
LEFT JOIN (
    SELECT Unified_Consumer_Key, Brand_Code FROM HNK_CIAM_FullAudience_OptIn_WithBounces
    UNION
    SELECT Unified_Consumer_Key, Brand_Code FROM BM_CIAM_FullAudience_OptIn_WithBounces
    UNION
    SELECT Unified_Consumer_Key, Brand_Code FROM COORS_CIAM_FullAudience_OptIn_WithBounces
) o
    ON o.Unified_Consumer_Key = f.unified_consumer_id
   AND o.Brand_Code = u.Brand_Code
WHERE u.campaign IS NOT NULL
  AND u.data_sub_campaign IS NOT NULL
GROUP BY u.campaign, u.data_sub_campaign, u.Brand_Code