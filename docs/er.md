# ER-диаграмма компьютерного клуба

```mermaid
erDiagram
    APP_USER ||--o{ BOOKING : "оформляет"
    COMPUTER ||--o{ BOOKING : "резервируется"
    COMPUTER ||--o{ COMPUTER_GAME : "имеет установки"
    GAME ||--o{ COMPUTER_GAME : "установлена"

    APP_USER {
        bigint user_id PK
        text email UK
        text full_name
        text role
    }
    COMPUTER {
        bigint computer_id PK
        text code UK
        integer hourly_rate
    }
    BOOKING {
        bigint booking_id PK
        bigint user_id FK
        bigint computer_id FK
        timestamptz starts_at
        timestamptz ends_at
        text status
    }
    GAME {
        bigint game_id PK
        text catalog_code UK
        text title
    }
    COMPUTER_GAME {
        bigint computer_id PK, FK
        bigint game_id PK, FK
    }
```

| Связь | Кардинальность и обязательность |
| --- | --- |
| Пользователь → бронь | Один пользователь оформляет 0..N броней. У каждой брони ровно один пользователь. |
| Компьютер → бронь | У компьютера 0..N броней. В каждой брони ровно один компьютер. |
| Компьютер → установка | На компьютере 0..N установок. Установка принадлежит ровно одному компьютеру. |
| Игра → установка | У игры 0..N установок. Каждая установка относится ровно к одной игре. |

**M:N.** На компьютере может быть несколько игр, а игра может быть установлена на нескольких компьютерах. Список игр компьютера и список компьютеров игры — многозначные атрибуты, которые представлены строками `computer_game`.

`computer_game` — зависимая ассоциативная сущность. Она идентифицируется ключами обеих родительских записей и не может существовать отдельно от них. Рекурсивная связь для требований клуба не понадобилась.

`PK` обозначает первичный ключ, `FK` — внешний, `UK` — альтернативный уникальный ключ. Обязательность атрибутов выражена через `NOT NULL` и первичные ключи в [schema.sql](../schema.sql).
