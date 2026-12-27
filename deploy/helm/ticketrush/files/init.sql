-- Runs once, on first start of an empty Postgres volume
CREATE TABLE events (
    id        SERIAL PRIMARY KEY,
    name      TEXT        NOT NULL,
    starts_at TIMESTAMPTZ NOT NULL
);

CREATE TABLE seats (
    id          SERIAL PRIMARY KEY,
    event_id    INT  NOT NULL REFERENCES events(id),
    label       TEXT NOT NULL,
    status      TEXT NOT NULL DEFAULT 'AVAILABLE' CHECK (status IN ('AVAILABLE','RESERVED')),
    customer    TEXT,
    reserved_at TIMESTAMPTZ,
    UNIQUE (event_id, label)
);
CREATE INDEX idx_seats_event_status ON seats(event_id, status);

INSERT INTO events (name, starts_at) VALUES
  ('Concert Sai Gon 2027', '2027-03-15 19:00:00+07'),
  ('Tech Conference Ha Noi', '2027-04-20 08:30:00+07');

-- 100 seats per event: A1..A10 ... J1..J10
INSERT INTO seats (event_id, label)
SELECT e.id, chr(64 + r) || c
FROM events e, generate_series(1,10) r, generate_series(1,10) c;
