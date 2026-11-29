SELECT
    c.Consumer_Key,
    c.Email_Address,
    c.Phone_Number,
    c.Locale,
    c.First_Name,
    c.Created_Date,
    c.OpCo,
    c.URL,
    c.Brand_Code,
    c.Consent_Status,
    c.Unified_Consumer_Key,
    c.First_Coors_InteractionDate
FROM [COORS_CIAM_FullAudience_OptIn_WithBounces] c
LEFT JOIN [HIL_WebPower_ExclusionList] wel
    ON c.Email_Address = wel.EmailAddress
WHERE wel.EmailAddress IS NULL