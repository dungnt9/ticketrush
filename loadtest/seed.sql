-- Extra stock for the load test: 200 events x 100 seats = 20,000 seats.
-- With the 200 demo seats alone, sales end in seconds and the test measures only "sold out" (409).
-- Safe to run again: it starts from a clean set. Remove everything with cleanup.sql.
DELETE FROM seats WHERE event_id IN (SELECT id FROM events WHERE name LIKE 'Load test %');
DELETE FROM events WHERE name LIKE 'Load test %';

INSERT INTO events (name, starts_at)
SELECT 'Load test ' || n, '2027-06-01 19:00:00+07' FROM generate_series(1, 200) n;

INSERT INTO seats (event_id, label)
SELECT e.id, chr(64 + r) || c
FROM events e, generate_series(1, 10) r, generate_series(1, 10) c
WHERE e.name LIKE 'Load test %';

ANALYZE seats;
