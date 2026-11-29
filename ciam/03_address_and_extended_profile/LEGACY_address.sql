SELECT
    CAST(HASHBYTES('MD5', 'addr:' + Consumer_Key) AS UNIQUEIDENTIFIER) AS address_id,
    Consumer_Key AS consumer_id,
    'default' AS type,
    Address_Line_1 AS address_line_1,
    Address_Line_2 AS address_line_2,
    Postal_Code AS postal_code,
    City AS city,
    Region_Code AS state,
    CASE
        WHEN Country_Code = 'IE' THEN 'Ireland'
        ELSE Country_Code
    END AS country
FROM PDS_Unified_Consumer_Address