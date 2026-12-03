BEGIN;

CREATE EXTENSION btree_gist;

CREATE TABLE app_user (
    user_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    email text NOT NULL UNIQUE CHECK (position('@' in email) > 1),
    full_name text NOT NULL CHECK (btrim(full_name) <> ''),
    role text NOT NULL DEFAULT 'client' CHECK (role IN ('client', 'employee', 'admin'))
);

CREATE TABLE computer (
    computer_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code text NOT NULL UNIQUE CHECK (btrim(code) <> ''),
    hourly_rate integer NOT NULL CHECK (hourly_rate > 0)
);

CREATE TABLE booking (
    booking_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    computer_id bigint NOT NULL REFERENCES computer (computer_id) ON DELETE RESTRICT,
    user_id bigint NOT NULL REFERENCES app_user (user_id) ON DELETE RESTRICT,
    starts_at timestamptz NOT NULL,
    ends_at timestamptz NOT NULL,
    status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'cancelled')),
    CHECK (starts_at < ends_at),
    CONSTRAINT booking_no_overlap EXCLUDE USING gist (
        computer_id WITH =,
        tstzrange(starts_at, ends_at, '[)') WITH &&
    ) WHERE (status = 'active')
);

COMMIT;
