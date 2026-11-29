SELECT
    hnk.Consumer_Key,
    hnk.Email_Address,
    hnk.Phone_Number,
    hnk.Locale,
    hnk.First_Name,
    hnk.Created_Date,
    hnk.OpCo,
    hnk.URL,
    hnk.Brand_Code,
    hnk.Consent_Status,
    hnk.Unified_Consumer_Key,
    hnk.First_HNK_InteractionDate
FROM [HNK_CIAM_FullAudience_OptIn_WithBounces] hnk
LEFT JOIN [HIL_WebPower_ExclusionList] wel
    ON hnk.Email_Address = wel.EmailAddress
WHERE wel.EmailAddress IS NULL