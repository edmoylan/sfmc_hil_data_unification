SELECT
    'B0001' AS Brand_Code,
    COUNT(x.Email_Address) AS Volume_OptIn
FROM HNK_CIAM_FullAudience x
UNION ALL
SELECT
    'B0235' AS Brand_Code,
    COUNT(x.Email_Address) AS Volume_OptIn
FROM BM_CIAM_FullAudience x
UNION ALL
SELECT
    'B0286' AS Brand_Code,
    COUNT(x.Email_Address) AS Volume_OptIn
FROM COORS_CIAM_FullAudience x
UNION ALL
SELECT
    'B3632' AS Brand_Code,
    COUNT(x.Email_Address) AS Volume_OptIn
FROM OT_Email_FullAudience x
UNION ALL
SELECT
    'B5669' AS Brand_Code,
    COUNT(x.Email_Address) AS Volume_OptIn
FROM Madri_Email_FullAudience x