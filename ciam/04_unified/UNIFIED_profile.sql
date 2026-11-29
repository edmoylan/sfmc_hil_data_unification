SELECT
    x.consumer_id,
    x.created_time,
    x.updated_time,
    x.given_name,
    x.family_name,
    x.middle_name,
    x.email,
    x.email_verified,
    x.mobile_number,
    x.mobile_number_verified,
    x.locale,
    x.birthdate,
    x.one_trust_token,
    x.ciam_id
FROM (
    SELECT
        COALESCE(l.unified_consumer_id, s.source_consumer_id) AS consumer_id,
        MIN(s.created_time) OVER (
            PARTITION BY COALESCE(l.unified_consumer_id, s.source_consumer_id)
        ) AS created_time,
        s.updated_time,
        s.given_name,
        s.family_name,
        s.middle_name,
        s.email,
        s.email_verified,
        s.mobile_number,
        s.mobile_number_verified,
        s.locale,
        s.birthdate,
        s.one_trust_token,
        MAX(s.ciam_id) OVER (
            PARTITION BY COALESCE(l.unified_consumer_id, s.source_consumer_id)
        ) AS ciam_id,
        ROW_NUMBER() OVER (
            PARTITION BY COALESCE(l.unified_consumer_id, s.source_consumer_id)
            ORDER BY s.src_priority, s.updated_time DESC, s.created_time DESC
        ) AS rn
    FROM (
        SELECT
            p.consumer_id      AS source_consumer_id,
            p.created_time, p.updated_time,
            p.given_name, p.family_name, p.middle_name,
            p.email, p.email_verified,
            p.mobile_number, p.mobile_number_verified,
            p.locale, p.birthdate, p.one_trust_token,
            p.consumer_id      AS ciam_id,
            1                  AS src_priority
        FROM [profile] p

        UNION ALL

        SELECT
            lp.consumer_id     AS source_consumer_id,
            lp.created_time, lp.updated_time,
            lp.given_name, lp.family_name, lp.middle_name,
            lp.email, lp.email_verified,
            lp.mobile_number, lp.mobile_number_verified,
            lp.locale, lp.birthdate, lp.one_trust_token,
            CAST(NULL AS NVARCHAR(255)) AS ciam_id,
            2                  AS src_priority
        FROM [LEGACY_profile] lp
    ) s
    LEFT JOIN (
        SELECT
            consumer_id,
            unified_consumer_id,
            ROW_NUMBER() OVER (
                PARTITION BY consumer_id
                ORDER BY Unified_Date DESC
            ) AS link_rn
        FROM [CIAM_IdentityLink]
    ) l
        ON  l.consumer_id = s.source_consumer_id
        AND l.link_rn = 1
) x
WHERE x.rn = 1