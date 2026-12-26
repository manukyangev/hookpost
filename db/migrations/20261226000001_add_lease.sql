-- migrate:up
ALTER TABLE events ADD COLUMN locked_until timestamptz;
CREATE INDEX events_due_idx ON events (next_attempt_at)
    WHERE status IN ('pending', 'failed', 'running');

-- migrate:down
DROP INDEX events_due_idx;
ALTER TABLE events DROP COLUMN locked_until;