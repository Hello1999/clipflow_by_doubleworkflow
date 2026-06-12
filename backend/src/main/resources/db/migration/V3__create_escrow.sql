CREATE TABLE group_key_escrow (
    account_id  UUID  PRIMARY KEY REFERENCES accounts(id) ON DELETE CASCADE,
    ciphertext  TEXT  NOT NULL,
    salt        TEXT  NOT NULL,
    updated_at  TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);
