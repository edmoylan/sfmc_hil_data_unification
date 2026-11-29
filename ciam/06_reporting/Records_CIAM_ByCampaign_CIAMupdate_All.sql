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
    LEFT(u.campaign + ' - ' + u.data_sub_campaign, 254) AS Campaign_Name,
    'CIAM' AS Source,
    MIN(u.interaction_time) AS Campaign_Start_Date,
    MAX(u.interaction_time) AS Campaign_End_Date,
    COUNT(DISTINCT u.consumer_id) AS Volume_All
FROM (
    SELECT consumer_id, campaign, data_sub_campaign, interaction_time, 'B0235' AS Brand_Code
    FROM interaction_moretti_experience
    UNION ALL
    SELECT consumer_id, campaign, data_sub_campaign, interaction_time, 'B0001' AS Brand_Code
    FROM interaction_uncapped
    UNION ALL
    SELECT consumer_id, campaign, data_sub_campaign, interaction_time, 'B0001' AS Brand_Code
    FROM interaction_greenlight
    UNION ALL
    SELECT consumer_id, campaign, data_sub_campaign, interaction_time, 'B0286' AS Brand_Code
    FROM interaction_coors_2026
) u
WHERE u.campaign IS NOT NULL
  AND u.data_sub_campaign IS NOT NULL
GROUP BY u.campaign, u.data_sub_campaign, u.Brand_Code