BEGIN;

-- Отдельная под-транзакция для каждого ожидаемого отказа.
-- Другой SQLSTATE или другое ограничение останавливают проверку.
CREATE FUNCTION pg_temp.expect_error(statement text, expected_state text, expected_name text)
RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    actual_state text;
    actual_name text;
    actual_column text;
BEGIN
    BEGIN
        EXECUTE statement;
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS
            actual_state = RETURNED_SQLSTATE,
            actual_name = CONSTRAINT_NAME,
            actual_column = COLUMN_NAME;
        IF actual_state = expected_state
            AND coalesce(nullif(actual_name, ''), actual_column) = expected_name THEN
            RAISE NOTICE 'OK: % %', actual_state, expected_name;
            RETURN;
        END IF;
        RAISE;
    END;
    RAISE EXCEPTION 'Ожидалась ошибка % для %, но запрос выполнился', expected_state, expected_name;
END;
$$;

-- Позитивные примеры PK, UNIQUE, NOT NULL, CHECK, DEFAULT и FK.
INSERT INTO app_user (user_id, email, full_name) OVERRIDING SYSTEM VALUE
VALUES (-201, 'constraints-p2@example.com', 'Test Player');
INSERT INTO computer (computer_id, code, hourly_rate) OVERRIDING SYSTEM VALUE
VALUES (-201, 'P2-PC01', 150), (-202, 'P2-PC02', 250);
INSERT INTO game (game_id, catalog_code, title) OVERRIDING SYSTEM VALUE
VALUES (-201, 'P2-GAME01', 'Arena'), (-202, 'P2-GAME02', 'Rally');
INSERT INTO computer_game (computer_id, game_id)
VALUES (-201, -201), (-201, -202), (-202, -201), (-202, -202);

-- Смежный интервал, бронь другого ПК и отменённая бронь допустимы.
INSERT INTO booking (booking_id, user_id, computer_id, starts_at, ends_at, status)
OVERRIDING SYSTEM VALUE VALUES
    (-201, -201, -201, '2030-01-15 10:00+03', '2030-01-15 11:00+03', DEFAULT),
    (-202, -201, -201, '2030-01-15 11:00+03', '2030-01-15 12:00+03', 'active'),
    (-203, -201, -202, '2030-01-15 10:00+03', '2030-01-15 11:00+03', 'active'),
    (-204, -201, -201, '2030-01-15 10:00+03', '2030-01-15 11:00+03', 'cancelled');

DO $$
BEGIN
    IF (SELECT role FROM app_user WHERE user_id = -201) IS DISTINCT FROM 'client'
        OR (SELECT status FROM booking WHERE booking_id = -201) IS DISTINCT FROM 'active' THEN
        RAISE EXCEPTION 'Не применились значения DEFAULT';
    END IF;
    RAISE NOTICE 'OK: DEFAULT client, active';
END;
$$;

-- Повтор первичного ключа. Ожидается SQLSTATE 23505.
SELECT pg_temp.expect_error(
    $sql$INSERT INTO app_user OVERRIDING SYSTEM VALUE VALUES (-201, 'other@example.com', 'Other')$sql$,
    '23505', 'app_user_pkey'
);
SELECT pg_temp.expect_error(
    $sql$INSERT INTO computer OVERRIDING SYSTEM VALUE VALUES (-201, 'P2-OTHER', 150)$sql$,
    '23505', 'computer_pkey'
);
SELECT pg_temp.expect_error(
    $sql$INSERT INTO game OVERRIDING SYSTEM VALUE VALUES (-201, 'P2-OTHER', 'Other')$sql$,
    '23505', 'game_pkey'
);
SELECT pg_temp.expect_error(
    $sql$INSERT INTO computer_game VALUES (-201, -201)$sql$,
    '23505', 'computer_game_pkey'
);
SELECT pg_temp.expect_error(
    $sql$INSERT INTO booking OVERRIDING SYSTEM VALUE VALUES (-201, -201, -201, '2030-01-15 10:30+03', '2030-01-15 11:30+03', 'cancelled')$sql$,
    '23505', 'booking_pkey'
);

-- Повтор альтернативного ключа. Ожидается SQLSTATE 23505.
SELECT pg_temp.expect_error(
    $sql$INSERT INTO app_user (email, full_name) VALUES ('constraints-p2@example.com', 'Other')$sql$,
    '23505', 'app_user_email_key'
);
SELECT pg_temp.expect_error(
    $sql$INSERT INTO computer (code, hourly_rate) VALUES ('P2-PC01', 150)$sql$,
    '23505', 'computer_code_key'
);
SELECT pg_temp.expect_error(
    $sql$INSERT INTO game (catalog_code, title) VALUES ('P2-GAME01', 'Other')$sql$,
    '23505', 'game_catalog_code_key'
);

-- NULL в обязательных полях, включая поля составного ключа. Ожидается SQLSTATE 23502.
SELECT pg_temp.expect_error(
    $sql$UPDATE app_user SET email = NULL WHERE user_id = -201$sql$,
    '23502', 'email'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE app_user SET full_name = NULL WHERE user_id = -201$sql$,
    '23502', 'full_name'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE app_user SET role = NULL WHERE user_id = -201$sql$,
    '23502', 'role'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE computer SET code = NULL WHERE computer_id = -201$sql$,
    '23502', 'code'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE computer SET hourly_rate = NULL WHERE computer_id = -201$sql$,
    '23502', 'hourly_rate'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE game SET catalog_code = NULL WHERE game_id = -201$sql$,
    '23502', 'catalog_code'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE game SET title = NULL WHERE game_id = -201$sql$,
    '23502', 'title'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE computer_game SET computer_id = NULL WHERE computer_id = -201 AND game_id = -201$sql$,
    '23502', 'computer_id'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE computer_game SET game_id = NULL WHERE computer_id = -201 AND game_id = -201$sql$,
    '23502', 'game_id'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE booking SET user_id = NULL WHERE booking_id = -201$sql$,
    '23502', 'user_id'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE booking SET computer_id = NULL WHERE booking_id = -201$sql$,
    '23502', 'computer_id'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE booking SET starts_at = NULL WHERE booking_id = -201$sql$,
    '23502', 'starts_at'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE booking SET ends_at = NULL WHERE booking_id = -201$sql$,
    '23502', 'ends_at'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE booking SET status = NULL WHERE booking_id = -201$sql$,
    '23502', 'status'
);
SELECT pg_temp.expect_error(
    $sql$INSERT INTO app_user (user_id, email, full_name) OVERRIDING SYSTEM VALUE VALUES (NULL, 'null@example.com', 'Null')$sql$,
    '23502', 'user_id'
);
SELECT pg_temp.expect_error(
    $sql$INSERT INTO computer (computer_id, code, hourly_rate) OVERRIDING SYSTEM VALUE VALUES (NULL, 'P2-NULL', 150)$sql$,
    '23502', 'computer_id'
);
SELECT pg_temp.expect_error(
    $sql$INSERT INTO game (game_id, catalog_code, title) OVERRIDING SYSTEM VALUE VALUES (NULL, 'P2-NULL', 'Null')$sql$,
    '23502', 'game_id'
);
SELECT pg_temp.expect_error(
    $sql$INSERT INTO booking (booking_id, user_id, computer_id, starts_at, ends_at, status) OVERRIDING SYSTEM VALUE VALUES (NULL, -201, -201, '2030-01-15 10:30+03', '2030-01-15 11:30+03', 'cancelled')$sql$,
    '23502', 'booking_id'
);

-- Некорректные значения, в том числе явно переданный недопустимый статус вместо DEFAULT. Ожидается SQLSTATE 23514.
SELECT pg_temp.expect_error(
    $sql$UPDATE app_user SET email = 'invalid' WHERE user_id = -201$sql$,
    '23514', 'app_user_email_valid'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE app_user SET full_name = ' ' WHERE user_id = -201$sql$,
    '23514', 'app_user_name_valid'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE app_user SET role = 'unknown' WHERE user_id = -201$sql$,
    '23514', 'app_user_role_valid'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE computer SET code = ' ' WHERE computer_id = -201$sql$,
    '23514', 'computer_code_valid'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE computer SET hourly_rate = 0 WHERE computer_id = -201$sql$,
    '23514', 'computer_rate_positive'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE booking SET status = 'unknown' WHERE booking_id = -201$sql$,
    '23514', 'booking_status_valid'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE booking SET ends_at = starts_at WHERE booking_id = -201$sql$,
    '23514', 'booking_interval_valid'
);

-- Отсутствующие родительские записи и удаление при ON DELETE RESTRICT. Ожидается SQLSTATE 23503.
SELECT pg_temp.expect_error(
    $sql$INSERT INTO booking (user_id, computer_id, starts_at, ends_at) VALUES (-999, -201, '2030-01-15 12:00+03', '2030-01-15 13:00+03')$sql$,
    '23503', 'booking_user_id_fkey'
);
SELECT pg_temp.expect_error(
    $sql$INSERT INTO booking (user_id, computer_id, starts_at, ends_at) VALUES (-201, -999, '2030-01-15 10:30+03', '2030-01-15 11:30+03')$sql$,
    '23503', 'booking_computer_id_fkey'
);
SELECT pg_temp.expect_error(
    $sql$INSERT INTO computer_game VALUES (-999, -201)$sql$,
    '23503', 'computer_game_computer_id_fkey'
);
SELECT pg_temp.expect_error(
    $sql$INSERT INTO computer_game VALUES (-201, -999)$sql$,
    '23503', 'computer_game_game_id_fkey'
);
SELECT pg_temp.expect_error(
    $sql$DELETE FROM app_user WHERE user_id = -201$sql$,
    '23503', 'booking_user_id_fkey'
);
SELECT pg_temp.expect_error(
    $sql$DELETE FROM computer WHERE computer_id = -201$sql$,
    '23503', 'booking_computer_id_fkey'
);

-- Пересечение двух активных броней одного компьютера. Ожидается SQLSTATE 23P01.
SELECT pg_temp.expect_error(
    $sql$INSERT INTO booking (user_id, computer_id, starts_at, ends_at) VALUES (-201, -201, '2030-01-15 10:30+03', '2030-01-15 11:30+03')$sql$,
    '23P01', 'booking_no_overlap'
);
SELECT pg_temp.expect_error(
    $sql$UPDATE booking SET status = 'active' WHERE booking_id = -204$sql$,
    '23P01', 'booking_no_overlap'
);

-- CASCADE удаляет установки с любой стороны, сохраняя второй родительский объект.
-- Компьютер с бронью выше удалять нельзя. Сначала удаляем его тестовую бронь.
DELETE FROM game WHERE game_id = -202;
DELETE FROM booking WHERE booking_id = -203;
DELETE FROM computer WHERE computer_id = -202;

DO $$
BEGIN
    IF (SELECT count(*) FROM computer_game WHERE computer_id IN (-201, -202)) <> 1
        OR NOT EXISTS (SELECT FROM computer_game WHERE computer_id = -201 AND game_id = -201) THEN
        RAISE EXCEPTION 'ON DELETE CASCADE удалил неверный набор установок';
    END IF;
    RAISE NOTICE 'OK: ON DELETE CASCADE с обеих сторон';
END;
$$;

ROLLBACK;
