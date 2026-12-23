WITH paid_sessions AS (
    -- Отбираем только платные сессии согласно списку medium
    SELECT 
        visitor_id,
        visit_date,
        source AS utm_source,
        medium AS utm_medium,
        campaign AS utm_campaign
    FROM sessions
    WHERE medium IN ('cpc', 'cpm', 'cpa', 'youtube', 'cpp', 'tg', 'social')
),
attributed_leads AS (
    -- Для каждого лида находим все платные сессии, которые были до или во время его создания
    -- и ранжируем их по дате визита (от поздних к ранним)
    SELECT 
        l.lead_id,
        l.visitor_id,
        l.created_at,
        l.amount,
        l.closing_reason,
        l.status_id,
        ps.visit_date,
        ROW_NUMBER() OVER(PARTITION BY l.lead_id ORDER BY ps.visit_date DESC) AS rn
    FROM leads l
    JOIN paid_sessions ps 
        ON l.visitor_id = ps.visitor_id 
        AND ps.visit_date <= l.created_at
),
last_paid_clicks AS (
    -- Оставляем только ту сессию, которая была последней перед конверсией (rn = 1)
    SELECT 
        visitor_id,
        visit_date,
        lead_id,
        created_at,
        amount,
        closing_reason,
        status_id
    FROM attributed_leads
    WHERE rn = 1
)
-- Соединяем все платные сессии с атрибутированными лидами. 
-- Если сессия не привела к лиду (или не была последним платным кликом для лида), поля лида будут NULL.
SELECT 
    ps.visitor_id,
    ps.visit_date,
    ps.utm_source,
    ps.utm_medium,
    ps.utm_campaign,
    lpc.lead_id,
    lpc.created_at,
    lpc.amount,
    CASE lpc.closing_reason
        WHEN 'successful_sale' THEN 'Успешная продажа'
        WHEN 'not_realized' THEN 'Не реализовано'
        WHEN 'in_progress' THEN 'В работе'
        ELSE NULL
    END AS closing_reason,
    lpc.status_id
FROM paid_sessions ps
LEFT JOIN last_paid_clicks lpc 
    ON ps.visitor_id = lpc.visitor_id 
    AND ps.visit_date = lpc.visit_date
ORDER BY 
    lpc.amount DESC NULLS LAST,
    ps.visit_date ASC,
    ps.utm_source ASC,
    ps.utm_medium ASC,
    ps.utm_campaign asc
LIMIT 10;