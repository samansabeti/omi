-- Screens of the free Pro week and what readers chose on each, for one namespace/build.
SELECT surface, event, choice, count(*) AS emitted, count(DISTINCT distinct_id) AS people
FROM events
WHERE app_namespace = :app_namespace AND build_number = :build_number
  AND event IN (
    'Pro Week Shown',
    'Pro Week Choice'
  )
GROUP BY surface, event, choice
ORDER BY surface, event, choice;
