CREATE TABLE file_chunks (
    id           UUID    PRIMARY KEY,
    transfer_id  TEXT    NOT NULL,
    account_id   UUID    NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
    to_device_id TEXT    NOT NULL,
    chunk_index  INTEGER NOT NULL,
    chunk_data   TEXT    NOT NULL,
    expires_at   TIMESTAMP WITH TIME ZONE NOT NULL,
    created_at   TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_file_chunks_transfer ON file_chunks(transfer_id, chunk_index);
