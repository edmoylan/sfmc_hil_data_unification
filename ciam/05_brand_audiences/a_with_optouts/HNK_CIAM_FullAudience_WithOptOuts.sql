SELECT
    x.Consumer_Key,
    x.Email_Address,
    x.Phone_Number,
    x.Locale,
    x.First_Name,
    x.Created_Date,
    x.OpCo,
    x.URL,
    x.Brand_Code,
    x.Unified_Consumer_Key,
    x.First_HNK_InteractionDate
FROM (
    SELECT
        LOWER(CONVERT(VARCHAR(64), HASHBYTES('SHA2_256', CAST(p.clean_email AS VARCHAR(254))), 2)) AS Consumer_Key,
        p.clean_email                     AS Email_Address,
        LEFT(p.mobile_number, 50)         AS Phone_Number,
        LEFT(p.locale, 5)                 AS Locale,
        p.given_name                      AS First_Name,
        p.created_time                    AS Created_Date,
        COALESCE(i.opco, 'IE001OC')       AS OpCo,
        i.data_webpage_url                AS URL,
        CASE LOWER(i.brand)
            WHEN 'heineken'     THEN 'B0001'
            WHEN 'birramoretti' THEN 'B0235'
            WHEN 'coors'        THEN 'B0286'
            ELSE i.brand
        END                               AS Brand_Code,
        p.consumer_id                     AS Unified_Consumer_Key,
        MIN(COALESCE(i.interaction_time, i.created_time)) OVER (
            PARTITION BY p.clean_email
        )                                 AS First_HNK_InteractionDate,
        ROW_NUMBER() OVER (
            PARTITION BY p.clean_email
            ORDER BY p.updated_time DESC, i.interaction_time DESC
        ) AS rn
    FROM (
        SELECT
            consumer_id,
            LOWER(LTRIM(RTRIM(email))) AS clean_email,
            mobile_number,
            locale,
            given_name,
            created_time,
            updated_time
        FROM [UNIFIED_profile]
        WHERE email IS NOT NULL
          AND email LIKE '%_@_%._%'
    ) p
    INNER JOIN [UNIFIED_interaction_heineken] i
        ON i.unified_consumer_id = p.consumer_id
) x
WHERE x.rn = 1