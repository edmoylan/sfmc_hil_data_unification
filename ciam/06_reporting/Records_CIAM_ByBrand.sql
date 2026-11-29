SELECT
    'B0001' AS Brand_Code,
    'Heineken' AS Brand_Name,
    COUNT(x.Email_Address) AS Volume_All
FROM HNK_CIAM_FullAudience_WithOptOuts x
UNION ALL
SELECT
    'B0235' AS Brand_Code,
    'Birra Moretti' AS Brand_Name,
    COUNT(x.Email_Address) AS Volume_All
FROM BM_CIAM_FullAudience_WithOptOuts x
UNION ALL
SELECT
    'B0286' AS Brand_Code,
    'Coors' AS Brand_Name,
    COUNT(x.Email_Address) AS Volume_All
FROM COORS_CIAM_FullAudience_WithOptOuts x
UNION ALL
SELECT
    'B3632' AS Brand_Code,
    'Orchard Thieves' AS Brand_Name,
    COUNT(x.Email_Address) AS Volume_All
FROM OT_Email_FullAudience_WithOptOuts x
UNION ALL
SELECT
    'B5669' AS Brand_Code,
    'Madri' AS Brand_Name,
    COUNT(x.Email_Address) AS Volume_All
FROM Madri_Email_FullAudience_WithOptOuts x