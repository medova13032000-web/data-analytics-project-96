-- Данные для дашборда, сначала создаётся датасет, далее переходим в сам датасет и создаём новые столбцы с формулами


WITH last_paid_sessions AS (
    -- Последний платный клик каждого посетителя
    SELECT
        visitor_id,
        visit_date,
        source AS utm_source,
        medium AS utm_medium,
        campaign AS utm_campaign,
        ROW_NUMBER() OVER (
            PARTITION BY visitor_id ORDER BY visit_date DESC
        ) AS rn
    FROM sessions
    WHERE medium IN ('cpc', 'cpm', 'cpa', 'youtube', 'cpp', 'tg', 'social')
),

last_paid_click AS (
    -- Лид привязывается, если создан после (во время) этого клика
    SELECT
        lps.visitor_id,
        lps.visit_date,
        lps.utm_source,
        lps.utm_medium,
        lps.utm_campaign,
        l.lead_id,
        l.amount,
        l.status_id
    FROM last_paid_sessions AS lps
    LEFT JOIN leads AS l
        ON lps.visitor_id = l.visitor_id
        AND lps.visit_date <= l.created_at
    WHERE lps.rn = 1
),

daily_stats AS (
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
    -- Расходы агрегируем до уровня день + метки (в таблицах строка на объявление)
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


-- Создание новых столбцов: CPU: IF(SUM([visitors_count]) = 0, NULL, SUM([total_cost]) / SUM([visitors_count]))
CPL:IF(SUM([leads_count]) = 0, NULL, SUM([total_cost]) / SUM([leads_count]))
CPPU:IF(SUM([purchases_count]) = 0, NULL, SUM([total_cost]) / SUM([purchases_count]))
ROI:IF(
    SUM([total_cost]) = 0,
    NULL,
    (SUM([revenue]) - SUM([total_cost])) / SUM([total_cost]) * 100
)


