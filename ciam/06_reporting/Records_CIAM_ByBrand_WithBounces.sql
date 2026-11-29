SELECT
    'B0001' AS Brand_Code,
    COUNT(x.Email_Address) AS Volume_OptIn_WithBounces
FROM HNK_CIAM_FullAudience_OptIn_WithBounces x
UNION ALL
SELECT
    'B0235' AS Brand_Code,
    COUNT(x.Email_Address) AS Volume_OptIn_WithBounces
FROM BM_CIAM_FullAudience_OptIn_WithBounces x
UNION ALL
SELECT
    'B0286' AS Brand_Code,
    COUNT(x.Email_Address) AS Volume_OptIn_WithBounces
FROM COORS_CIAM_FullAudience_OptIn_WithBounces x
UNION ALL
SELECT
    'B3632' AS Brand_Code,
    COUNT(x.Email_Address) AS Volume_OptIn_WithBounces
FROM OT_Email_FullAudience_OptIn_WithBounces x
UNION ALL
SELECT
    'B5669' AS Brand_Code,
    COUNT(x.Email_Address) AS Volume_OptIn_WithBounces
FROM Madri_Email_FullAudience_OptIn_WithBounces x