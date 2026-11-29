SELECT
  i.consumer_id,
  MIN(ISNULL(j.group_id, i.group_id)) AS computed_group
FROM CIAM_InitialIdentity i
LEFT JOIN CIAM_InitialIdentity j ON i.group_id = j.consumer_id
GROUP BY i.consumer_id
