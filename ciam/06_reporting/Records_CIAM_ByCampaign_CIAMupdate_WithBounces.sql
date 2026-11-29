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
    COUNT(DISTINCT CASE WHEN o.Unified_Consumer_Key IS NOT NULL THEN u.consumer_id END) AS Volume_OptIn_WithBounces
FROM (
    SELECT consumer_id, campaign, data_sub_campaign, 'B0235' AS Brand_Code
    FROM interaction_moretti_experience
    UNION ALL
    SELECT consumer_id, campaign, data_sub_campaign, 'B0001' AS Brand_Code
    FROM interaction_uncapped
    UNION ALL
    SELECT consumer_id, campaign, data_sub_campaign, 'B0001' AS Brand_Code
    FROM interaction_greenlight
    UNION ALL
    SELECT consumer_id, campaign, data_sub_campaign, 'B0286' AS Brand_Code
    FROM interaction_coors_2026
) u
LEFT JOIN UNIFIED_profile p
    ON p.ciam_id = u.consumer_id
LEFT JOIN (
    SELECT Unified_Consumer_Key, Brand_Code FROM HNK_CIAM_FullAudience_OptIn_WithBounces
    UNION
    SELECT Unified_Consumer_Key, Brand_Code FROM BM_CIAM_FullAudience_OptIn_WithBounces
    UNION
    SELECT Unified_Consumer_Key, Brand_Code FROM Coors_CIAM_FullAudience_OptIn_WithBounces
) o
    ON o.Unified_Consumer_Key = p.consumer_id
   AND o.Brand_Code = u.Brand_Code
WHERE u.campaign IS NOT NULL
  AND u.data_sub_campaign IS NOT NULL
GROUP BY u.campaign, u.data_sub_campaign, u.Brand_Code