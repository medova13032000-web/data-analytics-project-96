WITH paid_sessions AS (
    -- Платные сессии (модель Last Paid Click)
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
    -- Для каждого лида ищем последнюю платную сессию до создания лида
    SELECT
        l.lead_id,
        l.visitor_id,
        l.amount,
        l.status_id,
        ps.visit_date,
        ROW_NUMBER() OVER (
            PARTITION BY l.lead_id ORDER BY ps.visit_date DESC
        ) AS rn
    FROM leads AS l
    INNER JOIN paid_sessions AS ps
        ON l.visitor_id = ps.visitor_id
        AND ps.visit_date <= l.created_at
),

last_paid_click AS (
    -- Витрина атрибуции: все платные визиты + лид только у последнего платного клика
    SELECT
        ps.visitor_id,
        ps.visit_date,
        ps.utm_source,
        ps.utm_medium,
        ps.utm_campaign,
        al.lead_id,
        al.amount,
        al.status_id
    FROM paid_sessions AS ps
    LEFT JOIN attributed_leads AS al
        ON ps.visitor_id = al.visitor_id
        AND ps.visit_date = al.visit_date
        AND al.rn = 1
),

daily_stats AS (
    -- Агрегация визитов и лидов по дням и меткам
    SELECT
        visit_date::date AS visit_date,
        utm_source,
        utm_medium,
        utm_campaign,
        COUNT(visitor_id) AS visitors_count,
        COUNT(lead_id) AS leads_count,
        COUNT(CASE WHEN status_id = 142 THEN 1 END) AS purchases_count,
        SUM(CASE WHEN status_id = 142 THEN amount END) AS revenue
    FROM last_paid_click
    GROUP BY 1, 2, 3, 4
),

daily_costs AS (
    -- Расходы: суммируем объявления до уровня день + метки
    SELECT
        campaign_date::date AS campaign_date,
        utm_source,
        utm_medium,
        utm_campaign,
        SUM(daily_spent) AS total_cost
    FROM (
        SELECT campaign_date, utm_source, utm_medium, utm_campaign, daily_spent
        FROM ya_ads
        UNION ALL
        SELECT campaign_date, utm_source, utm_medium, utm_campaign, daily_spent
        FROM vk_ads
    ) AS ads
    GROUP BY 1, 2, 3, 4
)

SELECT
    ds.visit_date,
    ds.visitors_count,
    ds.utm_source,
    ds.utm_medium,
    ds.utm_campaign,
    dc.total_cost,
    ds.leads_count,
    ds.purchases_count,
    ds.revenue
FROM daily_stats AS ds
LEFT JOIN daily_costs AS dc
    ON ds.visit_date = dc.campaign_date
    AND ds.utm_source = dc.utm_source
    AND ds.utm_medium = dc.utm_medium
    AND ds.utm_campaign = dc.utm_campaign
ORDER BY
    ds.revenue DESC NULLS LAST,
    ds.visit_date ASC,
    ds.visitors_count DESC,
    ds.utm_source ASC,
    ds.utm_medium ASC,
    ds.utm_campaign asc
LIMIT 15;