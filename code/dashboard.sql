Запрос для создания новой базы данных для построения дашборда (marketing_metrics)

WITH paid_sessions AS (
    SELECT visitor_id, DATE(visit_date) AS visit_date,
           source AS utm_source, medium AS utm_medium, campaign AS utm_campaign
    FROM sessions
    WHERE medium IN ('cpc','cpm','cpa','youtube','cpp','tg','social')
),
visitor_counts AS (
    SELECT visit_date, utm_source, utm_medium, utm_campaign,
           COUNT(DISTINCT visitor_id) AS visitors_count
    FROM paid_sessions
    GROUP BY visit_date, utm_source, utm_medium, utm_campaign
),
attributed_leads AS (
    SELECT l.lead_id, l.amount, l.status_id,
           ps.visit_date, ps.utm_source, ps.utm_medium, ps.utm_campaign,
           ROW_NUMBER() OVER (PARTITION BY l.lead_id ORDER BY ps.visit_date DESC) AS rn
    FROM leads l
    JOIN paid_sessions ps ON l.visitor_id = ps.visitor_id AND ps.visit_date <= l.created_at
),
last_paid_leads AS (
    SELECT * FROM attributed_leads WHERE rn = 1
),
lead_stats AS (
    SELECT visit_date, utm_source, utm_medium, utm_campaign,
           COUNT(DISTINCT lead_id) AS leads_count,
           COUNT(DISTINCT CASE WHEN status_id = 142 THEN lead_id END) AS purchases_count,
           SUM(CASE WHEN status_id = 142 THEN amount ELSE 0 END) AS revenue
    FROM last_paid_leads
    GROUP BY visit_date, utm_source, utm_medium, utm_campaign
),
ad_costs AS (
    SELECT DATE(campaign_date) AS visit_date, utm_source, utm_medium, utm_campaign,
           SUM(daily_spent) AS total_cost
    FROM (
        SELECT campaign_date, utm_source, utm_medium, utm_campaign, daily_spent FROM vk_ads
        UNION ALL
        SELECT campaign_date, utm_source, utm_medium, utm_campaign, daily_spent FROM ya_ads
    ) all_ads
    GROUP BY DATE(campaign_date), utm_source, utm_medium, utm_campaign
),
full_data AS (
    SELECT vc.visit_date, vc.utm_source, vc.utm_medium, vc.utm_campaign,
           vc.visitors_count,
           COALESCE(ac.total_cost,0) AS total_cost,
           COALESCE(ls.leads_count,0) AS leads_count,
           COALESCE(ls.purchases_count,0) AS purchases_count,
           COALESCE(ls.revenue,0) AS revenue
    FROM visitor_counts vc
    LEFT JOIN lead_stats ls
      ON vc.visit_date=ls.visit_date AND vc.utm_source=ls.utm_source
     AND vc.utm_medium=ls.utm_medium AND vc.utm_campaign=ls.utm_campaign
    LEFT JOIN ad_costs ac
      ON vc.visit_date=ac.visit_date AND vc.utm_source=ac.utm_source
     AND vc.utm_medium=ac.utm_medium AND vc.utm_campaign=ac.utm_campaign
)
SELECT
    visit_date,
    utm_source,
    utm_medium,
    CASE
        WHEN utm_campaign = 'prof_python_search' THEN 'Профессия Python - поиск'
        WHEN utm_campaign = 'prof_python_vk'     THEN 'Профессия Python - VK'
        WHEN utm_campaign = 'prof_python_ya'     THEN 'Профессия Python - Яндекс'
        ELSE REPLACE(utm_campaign, '_', ' ')
    END AS campaign_name_ru,
    visitors_count,
    total_cost,
    leads_count,
    purchases_count,
    revenue,
    ROUND(total_cost::numeric / NULLIF(visitors_count,0), 2)   AS cpu,
    ROUND(total_cost::numeric / NULLIF(leads_count,0), 2)     AS cpl,
    ROUND(total_cost::numeric / NULLIF(purchases_count,0), 2) AS cppu,
    ROUND((revenue - total_cost)::numeric / NULLIF(total_cost,0) * 100, 2) AS roi
FROM full_data