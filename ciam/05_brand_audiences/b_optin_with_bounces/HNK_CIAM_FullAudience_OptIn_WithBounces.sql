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
FROM [HNK_CIAM_FullAudience_WithOptOuts] hnk
WHERE EXISTS (
        SELECT 1
        FROM [OT_IRELAND_PROD_TABLE_IRELANDMARKETING_Transformed] otim
        WHERE otim.identifier = hnk.Email_Address
          AND otim.option_status = 'CONFIRMED'
    )
  AND EXISTS (
        SELECT 1
        FROM [OT_IRELAND_PROD_TABLE_HEINEKEN_Transformed] oth
        WHERE oth.identifier = hnk.Email_Address
          AND oth.option_status = 'CONFIRMED'
    )