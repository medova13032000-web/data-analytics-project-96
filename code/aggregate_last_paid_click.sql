Расчет расходов

WITH paid_sessions AS (
    -- Фильтруем только платные сессии
    SELECT 
        visitor_id,
        visit_date,
        DATE(visit_date) AS visit_day,
        source AS utm_source,
        medium AS utm_medium,
        campaign AS utm_campaign
    FROM sessions 
    WHERE medium IN ('cpc', 'cpm', 'cpa', 'youtube', 'cpp', 'tg', 'social')
),
-- Считаем количество уникальных посетителей по дате и меткам
visitor_counts AS (
    SELECT 
        visit_day,
        utm_source,
        utm_medium,
        utm_campaign,
        COUNT(DISTINCT visitor_id) AS visitors_count
    FROM paid_sessions
    GROUP BY visit_day, utm_source, utm_medium, utm_campaign
),
-- Атрибуция лидов по модели Last Paid Click
attributed_leads AS (
    SELECT 
        l.lead_id,
        l.amount,
        l.status_id,
        ps.visitor_id,
        ps.visit_date,
        DATE(ps.visit_date) AS visit_day,
        ps.utm_source,
        ps.utm_medium,
        ps.utm_campaign,
        ROW_NUMBER() OVER (
            PARTITION BY l.lead_id 
            ORDER BY ps.visit_date DESC
        ) AS rn
    FROM leads l
    JOIN paid_sessions ps 
        ON l.visitor_id = ps.visitor_id 
        AND ps.visit_date <= l.created_at
),
-- Оставляем только последний платный клик для каждого лида
last_paid_leads AS (
    SELECT *
    FROM attributed_leads
    WHERE rn = 1
),
-- Агрегируем статистику по лидам
lead_stats AS (
    SELECT 
        visit_day,
        utm_source,
        utm_medium,
        utm_campaign,
        COUNT(DISTINCT lead_id) AS leads_count,
        COUNT(DISTINCT CASE WHEN status_id = 142 THEN lead_id END) AS purchases_count,
        SUM(CASE WHEN status_id = 142 THEN amount ELSE 0 END) AS revenue
    FROM last_paid_leads
    GROUP BY visit_day, utm_source, utm_medium, utm_campaign
),
-- Суммируем расходы из VK и Яндекс рекламы
ad_costs AS (
    SELECT 
        DATE(campaign_date) AS cost_date,
        utm_source,
        utm_medium,
        utm_campaign,
        SUM(daily_spent) AS total_cost
    FROM (
        SELECT campaign_date, utm_source, utm_medium, utm_campaign, daily_spent
        FROM vk_ads
        UNION ALL
        SELECT campaign_date, utm_source, utm_medium, utm_campaign, daily_spent
        FROM ya_ads
    )
    GROUP BY DATE(campaign_date), utm_source, utm_medium, utm_campaign
)
-- Финальная витрина
SELECT 
    vc.visit_day AS visit_date,
    vc.visitors_count,
    vc.utm_source,
    vc.utm_medium,
    vc.utm_campaign,
    COALESCE(ac.total_cost, 0) AS total_cost,
    COALESCE(ls.leads_count, 0) AS leads_count,
    COALESCE(ls.purchases_count, 0) AS purchases_count,
    COALESCE(ls.revenue, 0) AS revenue
FROM visitor_counts vc
LEFT JOIN lead_stats ls 
    ON vc.visit_day = ls.visit_day
    AND vc.utm_source = ls.utm_source
    AND vc.utm_medium = ls.utm_medium
    AND vc.utm_campaign = ls.utm_campaign
LEFT JOIN ad_costs ac 
    ON vc.visit_day = ac.cost_date
    AND vc.utm_source = ac.utm_source
    AND vc.utm_medium = ac.utm_medium
    AND vc.utm_campaign = ac.utm_campaign
ORDER BY 
    revenue DESC NULLS LAST,
    visit_date ASC,
    visitors_count DESC,
    utm_source ASC,
    utm_medium ASC,
    utm_campaign ASC
LIMIT 15;





