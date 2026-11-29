SELECT TOP 10000000
    we.Website_Engagement_Key AS interaction_id,
    we.Consumer_Key AS consumer_id,
    'heineken' AS brand,
    'ie01' as opco,
    CASE 
        WHEN LOWER(ca.Campaign_Name) LIKE '%greenlight%' THEN 'greenlight'
        ELSE 'uncapped'
    END AS campaign,
    we.Record_Created_Date AS interaction_time,
    we.Load_Date AS created_time,
    ca.Campaign_Name AS data_sub_campaign,
    we.Webpage_Url AS data_webpage_url,
    we.Source AS data_source,
    STRING_AGG(da.Affinity_Category, CHAR(59)) AS data_interests
FROM 
    PDS_Unified_Website_Engagament we
LEFT JOIN PDS_Campaign ca
    ON we.Campaign_Key = ca.Campaign_Key
LEFT JOIN (
    SELECT DISTINCT 
        Engagement_Key, 
        Affinity_Category
    FROM 
        PDS_Unified_Affinity
    WHERE 
        Affinity_Category IS NOT NULL
) da
    ON we.Website_Engagement_Key = da.Engagement_Key
WHERE 
    we.Brand_Code = 'B0001'
GROUP BY 
    we.Website_Engagement_Key,
    we.Consumer_Key,
    we.Campaign_Key,
    we.Record_Created_Date,
    we.Load_Date,
    ca.Campaign_Name,
    we.Webpage_Url,
    we.Source
ORDER BY
    we.Record_Created_Date