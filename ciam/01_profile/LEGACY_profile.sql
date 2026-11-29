SELECT TOP 100000000
    e.Consumer_Key AS consumer_id,
    NULLIF(
        LEAST(
            COALESCE(e.Record_Created_Date, '9999-12-31'),
            COALESCE(e.Record_Modified_Date, '9999-12-31'),
            COALESCE(c.Record_Created_Date, '9999-12-31'),
            COALESCE(c.Record_Modified_Date, '9999-12-31')
        ),
        '9999-12-31'
    ) AS created_time,
    NULLIF(
        GREATEST(
            COALESCE(e.Record_Created_Date, '1900-01-01'),
            COALESCE(e.Record_Modified_Date, '1900-01-01'),
            COALESCE(c.Record_Created_Date, '1900-01-01'),
            COALESCE(c.Record_Modified_Date, '1900-01-01')
        ),
        '1900-01-01'
    ) AS updated_time,
    c.First_Name AS given_name,
    c.Last_Name AS family_name,
    c.Middle_Name AS middle_name,
    e.Communication_Address AS email,
    e.Is_Verified AS email_verified,
    p.Communication_Number AS mobile_number,
    p.Is_Verified AS mobile_number_verified,
    c.Birthdate AS birthdate,
    e.source AS source
FROM 
    PDS_Unified_Communication_Email e
LEFT JOIN 
    PDS_Unified_Consumer c
    ON e.Consumer_Key = c.Consumer_Key
LEFT JOIN 
    PDS_Unified_Communication_Phone p
    ON e.Consumer_Key = p.Consumer_Key
ORDER BY 
    created_time ASC