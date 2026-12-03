# Практика 1. Бронирование компьютеров в компьютерном клубе

Я описала требования к сервису бронирования, обосновала выбор PostgreSQL и подготовила схему для локального запуска. Роли, сценарии, связи, ограничения и оценка нагрузки приведены в [требованиях](docs/requirements.md).

## Выбор СУБД

| Критерий | PostgreSQL 16 | MySQL 8.4 (InnoDB) | SQL Server 2022 |
| --- | --- | --- | --- |
| Модель данных и JSON | Реляционная, `json` и `jsonb`, для `jsonb` доступны GIN-индексы | Реляционная, собственный тип `JSON` | Реляционная, JSON обычно хранится в `nvarchar` и обрабатывается JSON-функциями |
| Транзакции и изоляция | MVCC, по умолчанию Read Committed, доступны Repeatable Read и Serializable | MVCC, по умолчанию Repeatable Read, четыре уровня изоляции | По умолчанию Read Committed, версионирование строк доступно через RCSI и Snapshot |
| Целостность | FK, CHECK, UNIQUE, EXCLUDE для запрета пересечения интервалов | FK, CHECK, UNIQUE, пересечения требуют транзакционной логики | FK, CHECK, UNIQUE, пересечения требуют транзакционной логики |
| Безопасность | Роли, GRANT и встроенные RLS-политики | Роли и GRANT, фильтрация строк через представления или приложение | Роли, GRANT и RLS с предикатами безопасности |
| Диагностика | `EXPLAIN ANALYZE`, `pg_stat_statements` | `EXPLAIN ANALYZE`, Performance Schema | Планы выполнения, Query Store |
| Стоимость и облако | Открытая лицензия, доступен как управляемая БД | Community Edition бесплатна, есть управляемые сервисы | Express и Developer бесплатны с разными ограничениями, Standard и Enterprise коммерческие, доступны управляемые варианты Azure |

Для проекта выбран PostgreSQL 16. Ограничение `EXCLUDE` защищает от двойной брони даже при одновременной отправке заявок. Внешние ключи сохраняют связи с пользователями и компьютерами, а RLS подходит для будущей изоляции клиентских данных. Сводные отчёты по компьютерам можно строить в той же БД обычными SQL-агрегатами при расчётном объёме около ста тысяч броней в год.

Документация: [PostgreSQL 16](https://www.postgresql.org/docs/16/), [MySQL 8.4](https://dev.mysql.com/doc/refman/8.4/en/), [SQL Server 2022](https://learn.microsoft.com/en-us/sql/sql-server/editions-and-components-of-sql-server-2022).

## SQL vs NoSQL

Сценарий — создание брони и просмотр расписания компьютера за день. Нужны поиск пересекающихся активных интервалов, чтение истории клиента и агрегирование броней по компьютерам и статусам.

| Вопрос | Реляционная модель | Документная модель |
| --- | --- | --- |
| Схема | Таблицы `computer`, `app_user`, `booking` со связями по ID | Документ компьютера содержит массив активных интервалов с `bookingId`, `userId`, началом и концом. Историю можно хранить отдельными документами. |
| Запросы и JOIN | Поиск интервалов ведётся в `booking`, JOIN добавляет сведения о компьютере и клиенте | Расписание одного компьютера читается из одного документа. История по клиенту ищется по отдельной коллекции либо требует поиска по массивам компьютеров. |
| Согласованность | Вставка выполняется транзакционно, FK проверяют ссылки, EXCLUDE проверяет пересечения | Для одного компьютера можно сделать условное атомарное обновление документа. Если запись истории вынесена отдельно, для согласованного обновления обоих документов нужна транзакция. |

Выбираем SQL: нужны независимые связи с пользователями и компьютерами, защита от пересечения при конкурентных записях и отчёты по историческим данным. Объём задачи позволяет использовать одну PostgreSQL-базу для всех трёх операций.

## Запуск

```bash
cp .env.example .env
docker compose up -d --wait
docker compose ps
```

## Smoke-тест

```bash
docker compose exec -T db psql -X -P pager=off -v ON_ERROR_STOP=1 -U app -d coworking < queries/01_smoke.sql
```

```sql
INSERT INTO booking (computer_id, user_id, starts_at, ends_at) VALUES (-1, -1, '2030-01-15 10:00+03', '2030-01-15 11:00+03');
```

Значения `-1` указывают на отсутствующие записи. Будет ошибка внешнего ключа `23503`, а бронь не сохраняется.

Вывод PostgreSQL 16:

```text
 coworking.public> SELECT version()
[2026-12-03 16:10:18] 1 row retrieved starting from 1 in 408 ms (execution: 9 ms, fetching: 399 ms)
[2026-12-03 16:10:18] coworking.public> INSERT INTO computer (code, hourly_rate)
                                        VALUES ('SMOKE-PC01', 150), ('SMOKE-PC02', 250)
                                        ON CONFLICT (code) DO NOTHING
[2026-12-03 16:10:18] completed in 8 ms
[2026-12-03 16:10:18] coworking.public> INSERT INTO app_user (email, full_name)
                                        VALUES ('smoke@example.com', 'Alice')
                                        ON CONFLICT (email) DO NOTHING
[2026-12-03 16:10:18] completed in 3 ms
[2026-12-03 16:10:18] coworking.public> SELECT code, hourly_rate FROM computer
                                        WHERE code IN ('SMOKE-PC01', 'SMOKE-PC02')
                                        ORDER BY code
[2026-12-03 16:10:18] 2 rows retrieved starting from 1 in 806 ms (execution: 9 ms, fetching: 797 ms)
[2026-12-03 16:10:18] coworking.public> SELECT email, full_name FROM app_user
                                        WHERE email = 'smoke@example.com'
[2026-12-03 16:10:19] 1 row retrieved starting from 1 in 628 ms (execution: 4 ms, fetching: 624 ms)
```

Вывод отдельного негативного запроса:

```text
[2026-12-03 16:09:35] coworking.public> INSERT INTO booking (computer_id, user_id, starts_at, ends_at) VALUES (-1, -1, '2030-01-15 10:00+03', '2030-01-15 11:00+03')
[2026-12-03 16:09:35] [23503] ERROR: insert or update on table "booking" violates foreign key constraint "booking_computer_id_fkey"
[2026-12-03 16:09:35] Подробности: Key (computer_id)=(-1) is not present in table "computer".
```

## Практика 2. ER-диаграмма и ограничения

[ER-диаграмма](docs/er.md) описывает пять сущностей. Связь между компьютерами и установленными играми (M:N) реализована через таблицу `computer_game`. Схема второй практики запускается отдельно от базы первой практики.

### Запуск

```bash
docker compose exec -T db createdb -U app computer_club_p2
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U app -d computer_club_p2 < schema.sql
docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -U app -d computer_club_p2 < queries/02_constraints.sql
```

В [запросах проверки](queries/02_constraints.sql) сначала создаются корректные записи. Каждый негативный пример проверяет ожидаемый код ошибки и имя ограничения или колонки. Итоговый `ROLLBACK` убирает тестовые строки. В GoLand можно подключиться к базе `computer_club_p2`. Чтобы увидеть исходную ошибку SQL, выполните отдельно запрос между маркерами `$sql$` из выбранного теста. Для проверок, которые зависят от тестовых записей, сначала выполните блок положительных вставок в той же транзакции.

### Ключи

| Сущность | Выбор | Что произойдёт при изменении естественного ключа |
| --- | --- | --- |
| Пользователь | `user_id` — суррогатный PK, `email` — альтернативный ключ. Адрес может измениться при смене почты. | Обновится запись в уникальном индексе по `email`. PK и внешний ключ `booking.user_id` сохранят прежние значения. |
| Компьютер | `computer_id` — суррогатный PK, `code` — альтернативный ключ. Код на инвентарной наклейке может измениться. | Обновится запись в уникальном индексе по `code`. Ссылки из `booking` и `computer_game` сохранятся, а индекс ограничения пересечений продолжит использовать прежний `computer_id`. |

При использовании email или кода как FK переименование потребовало бы обновления зависимых записей, например через `ON UPDATE CASCADE`, и обслуживающих их индексов.

### Результат проверки

Схема применена в PostgreSQL 16. Скрипт подтвердил 41 ожидаемую ошибку и две проверки поведения `DEFAULT` и `ON DELETE CASCADE`. После выполнения в таблице `booking` осталось 0 тестовых строк.
