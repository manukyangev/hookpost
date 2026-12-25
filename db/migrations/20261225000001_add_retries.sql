-- migrate:up
ALTER TABLE events
    ADD COLUMN attempts        integer     NOT NULL DEFAULT 0,
    ADD COLUMN next_attempt_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE events DROP CONSTRAINT events_status_check;
ALTER TABLE events ADD CONSTRAINT events_status_check
    CHECK (status IN ('pending', 'running', 'delivered', 'failed', 'dead'));

-- migrate:down
UPDATE events SET status = 'failed' WHERE status = 'dead';

ALTER TABLE events DROP CONSTRAINT events_status_check;
ALTER TABLE events ADD CONSTRAINT events_status_check
    CHECK (status IN ('pending', 'running', 'delivered', 'failed'));

ALTER TABLE events
    DROP COLUMN attempts,
    DROP COLUMN next_attempt_at;