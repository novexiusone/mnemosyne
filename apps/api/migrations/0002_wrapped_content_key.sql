-- The content key encrypted with a key derived from the password on the
-- client; the server can neither read it nor derive that key.
ALTER TABLE users ADD COLUMN wrapped_content_key TEXT;
