-- migrate:up
ALTER TABLE events DROP COLUMN locked_until;

-- migrate:down
ALTER TABLE events ADD COLUMN locked_until timestamptz;