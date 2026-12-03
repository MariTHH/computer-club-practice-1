\set ON_ERROR_STOP on
\pset pager off

SELECT version();

BEGIN;

INSERT INTO computer (code, hourly_rate)
VALUES ('SMOKE-PC01', 150), ('SMOKE-PC02', 250);

INSERT INTO app_user (email, full_name)
VALUES ('smoke@example.com', 'Alice');

INSERT INTO booking (computer_id, user_id, starts_at, ends_at)
SELECT computer_id, user_id, '2030-01-15 10:00+03', '2030-01-15 11:00+03'
FROM computer CROSS JOIN app_user
WHERE code = 'SMOKE-PC01' AND email = 'smoke@example.com';

SELECT code, hourly_rate FROM computer WHERE code IN ('SMOKE-PC01', 'SMOKE-PC02') ORDER BY code;
SELECT email, full_name FROM app_user WHERE email = 'smoke@example.com';
SELECT code, email, status FROM booking
JOIN computer USING (computer_id)
JOIN app_user USING (user_id)
WHERE email = 'smoke@example.com';

DO $$
BEGIN
    BEGIN
        INSERT INTO booking (computer_id, user_id, starts_at, ends_at)
        VALUES (-1, -1, '2030-01-15 10:00+03', '2030-01-15 11:00+03');
        RAISE EXCEPTION 'Expected foreign key violation';
    EXCEPTION WHEN foreign_key_violation THEN
        RAISE NOTICE 'Expected FK violation (%): %', SQLSTATE, SQLERRM;
    END;

    BEGIN
        INSERT INTO booking (computer_id, user_id, starts_at, ends_at)
        SELECT computer_id, user_id, '2030-01-15 10:30+03', '2030-01-15 11:30+03'
        FROM computer CROSS JOIN app_user
        WHERE code = 'SMOKE-PC01' AND email = 'smoke@example.com';
        RAISE EXCEPTION 'Expected exclusion constraint violation';
    EXCEPTION WHEN exclusion_violation THEN
        RAISE NOTICE 'Expected overlap violation (%): %', SQLSTATE, SQLERRM;
    END;
END $$;

-- Смежный интервал того же компьютера доступен.
INSERT INTO booking (computer_id, user_id, starts_at, ends_at)
SELECT computer_id, user_id, '2030-01-15 11:00+03', '2030-01-15 12:00+03'
FROM computer CROSS JOIN app_user
WHERE code = 'SMOKE-PC01' AND email = 'smoke@example.com'
RETURNING booking_id, status;

ROLLBACK;
