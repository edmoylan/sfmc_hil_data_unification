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
FROM [BM_CIAM_FullAudience_WithOptOuts] b
WHERE EXISTS (
        SELECT 1
        FROM [OT_IRELAND_PROD_TABLE_IRELANDMARKETING_Transformed] otim
        WHERE otim.identifier = b.Email_Address
          AND otim.option_status = 'CONFIRMED'
    )
  AND EXISTS (
        SELECT 1
        FROM [OT_IRELAND_PROD_TABLE_BIRRAMORETTI_Transformed] otb
        WHERE otb.identifier = b.Email_Address
          AND otb.option_status = 'CONFIRMED'
    )