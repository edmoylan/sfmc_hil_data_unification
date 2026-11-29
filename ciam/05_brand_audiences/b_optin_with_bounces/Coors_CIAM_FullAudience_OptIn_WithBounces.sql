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
FROM [COORS_CIAM_FullAudience_WithOptOuts] c
WHERE EXISTS (
        SELECT 1
        FROM [OT_IRELAND_PROD_TABLE_IRELANDMARKETING_Transformed] otim
        WHERE otim.identifier = c.Email_Address
          AND otim.option_status = 'CONFIRMED'
    )
  AND EXISTS (
        SELECT 1
        FROM [OT_IRELAND_PROD_TABLE_COORS_Transformed] otc
        WHERE otc.identifier = c.Email_Address
          AND otc.option_status = 'CONFIRMED'
    )