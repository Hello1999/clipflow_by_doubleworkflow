CREATE TABLE relay_messages (
    id          UUID    PRIMARY KEY,
    account_id  UUID    NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
    to_device_id TEXT   NOT NULL,
    frame_json  TEXT    NOT NULL,
    expires_at  TIMESTAMP WITH TIME ZONE NOT NULL,
    created_at  TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_relay_messages_delivery ON relay_messages(to_device_id, expires_at);
