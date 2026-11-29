SELECT
    x.interaction_id,
    x.unified_consumer_id,
    x.brand,
    x.opco,
    x.campaign,
    x.interaction_time,
    x.created_time,
    x.data_end_date,
    x.data_start_date,
    x.data_event_name,
    x.data_event_location,
    x.data_event_date,
    x.data_submission_id,
    x.data_submission_time,
    x.data_source,
    x.data_sub_campaign,
    x.data_webpage_url,
    x.data_interests,
    x.external_id,
    x.ciam_id,
    x.pds_unified_id
FROM (
    SELECT
        s.*,
        COALESCE(l.unified_consumer_id, s.source_consumer_id) AS unified_consumer_id,
        ROW_NUMBER() OVER (
            PARTITION BY s.interaction_id,
                         COALESCE(l.unified_consumer_id, s.source_consumer_id)
            ORDER BY s.src_priority, s.created_time DESC
        ) AS rn
    FROM (
        SELECT
            i.interaction_id,
            i.consumer_id      AS source_consumer_id,
            i.brand, i.opco, i.campaign,
            i.interaction_time, i.created_time,
            i.data_end_date, i.data_start_date,
            i.data_event_name, i.data_event_location, i.data_event_date,
            i.data_submission_id, i.data_submission_time,
            i.data_source, i.data_sub_campaign,
            i.data_webpage_url, i.data_interests,
            i.external_id,
            CAST(NULL AS NVARCHAR(255)) AS ciam_id,
            i.consumer_id      AS pds_unified_id,
            2                  AS src_priority
        FROM [LEGACY_interaction_heineken] i

        UNION ALL

        SELECT
            g.interaction_id,
            g.consumer_id      AS source_consumer_id,
            g.brand, g.opco, g.campaign,
            g.interaction_time, g.created_time,
            g.data_end_date, g.data_start_date,
            g.data_event_name, g.data_event_location, g.data_event_date,
            g.data_submission_id, g.data_submission_time,
            g.data_source, g.data_sub_campaign,
            g.data_webpage_url, g.data_interests,
            g.external_id,
            g.consumer_id      AS ciam_id,
            CAST(NULL AS NVARCHAR(255)) AS pds_unified_id,
            1                  AS src_priority
        FROM [interaction_greenlight] g

        UNION ALL

        SELECT
            u.interaction_id,
            u.consumer_id      AS source_consumer_id,
            u.brand, u.opco, u.campaign,
            u.interaction_time, u.created_time,
            u.data_end_date, u.data_start_date,
            u.data_event_name, u.data_event_location, u.data_event_date,
            u.data_submission_id, u.data_submission_time,
            u.data_source, u.data_sub_campaign,
            u.data_webpage_url, u.data_interests,
            u.external_id,
            u.consumer_id      AS ciam_id,
            CAST(NULL AS NVARCHAR(255)) AS pds_unified_id,
            1                  AS src_priority
        FROM [interaction_uncapped] u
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
    WHERE COALESCE(l.unified_consumer_id, s.source_consumer_id) IS NOT NULL
) x
WHERE x.rn = 1