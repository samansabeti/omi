-- Presence per event for one namespace/build (what the registry check runs). The per-screen read is pro-week.sql.
SELECT event, COUNT(*) AS emitted
FROM events
WHERE app_namespace = :app_namespace AND build_number = :build_number
  AND event IN (
    'Pro Week Shown',
    'Pro Week Choice'
  )
GROUP BY event;
