SELECT
    b.Consumer_Key,
    b.Email_Address,
    b.Phone_Number,
    b.Locale,
    b.First_Name,
    b.Created_Date,
    b.OpCo,
    b.URL,
    b.Brand_Code,
    b.Consent_Status,
    b.Unified_Consumer_Key,
    b.First_BM_InteractionDate
FROM [BM_CIAM_FullAudience_OptIn_WithBounces] b
LEFT JOIN [HIL_WebPower_ExclusionList] wel
    ON b.Email_Address = wel.EmailAddress
WHERE wel.EmailAddress IS NULL