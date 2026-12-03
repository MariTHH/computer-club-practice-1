-- 1. Версия PostgreSQL
SELECT version();

-- 2. Тестовые компьютеры и клиент
INSERT INTO computer (code, hourly_rate)
VALUES ('SMOKE-PC01', 150), ('SMOKE-PC02', 250)
ON CONFLICT (code) DO NOTHING;

INSERT INTO app_user (email, full_name)
VALUES ('smoke@example.com', 'Alice')
ON CONFLICT (email) DO NOTHING;

-- 3. Чтение тестовых данных
SELECT code, hourly_rate FROM computer
WHERE code IN ('SMOKE-PC01', 'SMOKE-PC02')
ORDER BY code;

SELECT email, full_name FROM app_user
WHERE email = 'smoke@example.com';

-- 4. Негативный тест FK. Раскомментируйте и выполните отдельно.
-- INSERT INTO booking (computer_id, user_id, starts_at, ends_at) VALUES (-1, -1, '2030-01-15 10:00+03', '2030-01-15 11:00+03');
