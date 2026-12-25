-- Presence per event for one namespace/build (what the registry check runs). The per-state read is home-balance-card.sql.
SELECT event, COUNT(*) AS emitted
FROM events
WHERE app_namespace = :app_namespace AND build_number = :build_number
  AND event IN (
    'Plan Balance Card Shown',
    'Plan Balance Sheet Choice'
  )
GROUP BY event;
