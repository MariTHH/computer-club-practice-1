BEGIN;

CREATE EXTENSION IF NOT EXISTS btree_gist;

CREATE TABLE app_user (
    user_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    email text NOT NULL CONSTRAINT app_user_email_key UNIQUE CONSTRAINT app_user_email_valid CHECK (position('@' in email) > 1),
    full_name text NOT NULL CONSTRAINT app_user_name_valid CHECK (btrim(full_name) <> ''),
    role text NOT NULL DEFAULT 'client' CONSTRAINT app_user_role_valid CHECK (role IN ('client', 'employee', 'admin'))
);

CREATE TABLE computer (
    computer_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code text NOT NULL CONSTRAINT computer_code_key UNIQUE CONSTRAINT computer_code_valid CHECK (btrim(code) <> ''),
    hourly_rate integer NOT NULL CONSTRAINT computer_rate_positive CHECK (hourly_rate > 0)
);

CREATE TABLE game (
    game_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    catalog_code text NOT NULL CONSTRAINT game_catalog_code_key UNIQUE,
    title text NOT NULL
);

CREATE TABLE computer_game (
    -- Список установок зависит от компьютера и игры. Удаление любой стороны
    -- удаляет только записи об установках.
    computer_id bigint REFERENCES computer (computer_id) ON DELETE CASCADE,
    game_id bigint REFERENCES game (game_id) ON DELETE CASCADE,
    PRIMARY KEY (computer_id, game_id)
);

CREATE TABLE booking (
    booking_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- Запись о бронировании должна сохранять ссылки на клиента и компьютер.
    user_id bigint NOT NULL REFERENCES app_user (user_id) ON DELETE RESTRICT,
    computer_id bigint NOT NULL REFERENCES computer (computer_id) ON DELETE RESTRICT,
    starts_at timestamptz NOT NULL,
    ends_at timestamptz NOT NULL,
    status text NOT NULL DEFAULT 'active' CONSTRAINT booking_status_valid CHECK (status IN ('active', 'cancelled')),
    CONSTRAINT booking_interval_valid CHECK (starts_at < ends_at),
    CONSTRAINT booking_no_overlap EXCLUDE USING gist (
        computer_id WITH =,
        tstzrange(starts_at, ends_at, '[)') WITH &&
    ) WHERE (status = 'active')
);

COMMENT ON TABLE computer_game IS 'Игры, установленные на компьютерах клуба';
COMMENT ON COLUMN computer.hourly_rate IS 'Стоимость одного часа в рублях';
COMMENT ON COLUMN booking.status IS 'Активная бронь занимает интервал. Отмена освобождает интервал';

COMMIT;
