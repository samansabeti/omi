-- Card shown and sheet choice per balance state for one namespace/build.
SELECT state, event, choice, count(*) AS emitted, count(DISTINCT distinct_id) AS people
FROM events
WHERE app_namespace = :app_namespace AND build_number = :build_number
  AND event IN (
    'Plan Balance Card Shown',
    'Plan Balance Sheet Choice'
  )
GROUP BY state, event, choice
ORDER BY state, event, choice;
