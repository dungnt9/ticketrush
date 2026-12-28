DELETE FROM seats WHERE event_id IN (SELECT id FROM events WHERE name LIKE 'Load test %');
DELETE FROM events WHERE name LIKE 'Load test %';
