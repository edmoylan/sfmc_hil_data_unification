SELECT
  mk.consumer_id,
  MIN(mk2.consumer_id) AS group_id
FROM CIAM_MatchKeys mk
JOIN CIAM_MatchKeys mk2 ON mk.match_key = mk2.match_key
GROUP BY mk.consumer_id
