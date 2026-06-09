--1. Підключитися та дослідити дані

SELECT*
FROM cohort_users_raw
LIMIT 10;

SELECT *
FROM cohort_events_raw
LIMIT 10;


--2. Очищення та трансформація дат у SQL

WITH users_parsed AS (
    SELECT
        user_id,
        signup_datetime AS original_string, -- залишаємо для перевірки
        promo_signup_flag,
        CASE 
            -- 1. Перевіряємо, чи рядок не порожній
            WHEN trim(signup_datetime) = '' OR signup_datetime IS NULL THEN NULL
            -- 2. Уніфікуємо розділювачі та перетворюємо у дату
            -- Оскільки формат день-місяць-рік, використовуємо 'DD-MM-YYYY'
            ELSE to_date(replace(replace(split_part(trim(signup_datetime), ' ', 1), '.', '-'), '/', '-'), 'DD-MM-YY')-- 'YY' коректно розпізнає і '25', і '2025'
        END AS signup_ts
        FROM cohort_users_raw)
-- Тестуємо результат
SELECT 
    user_id,
    promo_signup_flag,
    original_string, 
    signup_ts
FROM users_parsed
ORDER BY signup_ts ASC;

WITH events_parsed AS (
    SELECT
        user_id,
        event_type,
        event_datetime AS original_ts,
        CASE 
            -- 1. Валідація: ігноруємо пусті значення та явне сміття
            WHEN trim(event_datetime) = '' OR event_datetime IS NULL THEN NULL
            -- 2. Обробка: TRIM -> Split (прибираємо час) -> Replace (уніфікуємо розділювачі)
            ELSE to_date(replace(replace(split_part(trim(event_datetime), ' ', 1), '.', '-'), '/', '-'), 'DD-MM-YY') -- 'YY' коректно розпізнає і '25', і '2025'
        END AS event_ts
    FROM cohort_events_raw
)
-- Тестування результату
SELECT 
    user_id,
    event_type,
    original_ts,
    event_ts
FROM events_parsed
ORDER BY event_ts ASC;

--3.Об'єднання таблиць та побудова когортної таблиці

WITH users_parsed AS (
    SELECT
        user_id,
        promo_signup_flag,
        CASE 
            WHEN trim(signup_datetime) = '' OR signup_datetime IS NULL THEN NULL
            ELSE to_date(replace(replace(split_part(trim(signup_datetime), ' ', 1), '.', '-'), '/', '-'), 'DD-MM-YY')
        END AS signup_ts
    FROM cohort_users_raw
),
events_parsed AS (
    SELECT
        user_id,
        event_type,
        CASE 
            WHEN trim(event_datetime) = '' OR event_datetime IS NULL THEN NULL
            ELSE to_date(replace(replace(split_part(trim(event_datetime), ' ', 1), '.', '-'), '/', '-'), 'DD-MM-YY')
        END AS event_ts
    FROM cohort_events_raw
)
SELECT 
    e.user_id,
    -- 1. Визначаємо місяць залучення користувача (Когорта)
    date_trunc('month', u.signup_ts)::date AS cohort_month,
    u.promo_signup_flag,
     -- 2. Визначаємо місяць активності
    date_trunc('month', e.event_ts)::date AS activity_month,
    -- 3. Розрахунок різниці в місяцях (month_offset)
    (extract(year from e.event_ts) - extract(year from u.signup_ts)) * 12 +
    (extract(month from e.event_ts) - extract(month from u.signup_ts)) AS month_offset
FROM users_parsed u
JOIN events_parsed e ON u.user_id = e.user_id
WHERE u.signup_ts IS NOT NULL 
 AND e.event_ts IS NOT NULL 
 AND e.event_type IS NOT NULL 
 AND e.event_type <> 'test_event';

--4. Побудувати фінальну агреговану таблицю

WITH users_parsed AS (
    SELECT
        user_id,
        promo_signup_flag,
        CASE 
            WHEN trim(signup_datetime) = '' OR signup_datetime IS NULL THEN NULL
            ELSE to_date(replace(replace(split_part(trim(signup_datetime), ' ', 1), '.', '-'), '/', '-'), 'DD-MM-YY')
        END AS signup_ts
    FROM cohort_users_raw),
events_parsed AS (
    SELECT
        user_id,
        event_type,
        CASE 
            WHEN trim(event_datetime) = '' OR event_datetime IS NULL THEN NULL
            ELSE to_date(replace(replace(split_part(trim(event_datetime), ' ', 1), '.', '-'), '/', '-'), 'DD-MM-YY')
        END AS event_ts
    FROM cohort_events_raw),
user_activity AS (
    SELECT 
        e.user_id,
        date_trunc('month', u.signup_ts)::date AS cohort_month,
        u.promo_signup_flag,
        date_trunc('month', e.event_ts)::date AS activity_month,
        (extract(year from e.event_ts) - extract(year from u.signup_ts)) * 12 +
        (extract(month from e.event_ts) - extract(month from u.signup_ts)) AS month_offset
    FROM users_parsed u
    JOIN events_parsed e ON u.user_id = e.user_id
    WHERE u.signup_ts IS NOT NULL 
      AND e.event_ts IS NOT NULL 
      AND e.event_type IS NOT NULL 
      AND e.event_type <> 'test_event')
-- Фінальна агрегація
SELECT 
    promo_signup_flag,
    cohort_month,
    month_offset,
    COUNT(DISTINCT user_id) AS users_total
FROM user_activity
WHERE activity_month BETWEEN '2025-01-01' AND '2025-06-01' -- Обмеження періоду
GROUP BY 1, 2, 3
ORDER BY 1, 2, 3;