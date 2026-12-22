Работа с базой данных 
Данный запрос считает количество покупателей (COUNT) по столбцу customer_id из таблицы customers и выводит результат в одной строке в новом столбце customers_count

SELECT 
COUNT(customer_id) as customers_count
FROM customers


Анализ отдела продаж

Первый отчёт - топ-10 продавцов по суммарной выручке (top_10_total_income.csv)

-- Выручка каждой сделки находится по формуле = price * quantity, поэтому присоединяем products.
-- COUNT(sales_id) = количество сделок продавца, SUM(...) = суммарная выручка.
-- Округляем выручку вниз до целого FLOOR() и сортируем по убыванию выручки.

SELECT 
    CONCAT(e.first_name, ' ', e.last_name) AS seller,
    COUNT(s.sales_id) AS operations,
    FLOOR(SUM(p.price * s.quantity)) AS income
FROM sales s
JOIN employees e ON e.employee_id = s.sales_person_id
JOIN products  p ON p.product_id  = s.product_id
GROUP BY e.employee_id, e.first_name, e.last_name
ORDER BY income DESC
LIMIT 10;


Второй отчёт - продавцы со средней выручкой за сделку ниже общей средней (lowest_average_income.csv)

-- Средняя выручка продавца за одну сделку по формуле = AVG(price * quantity). 
-- В HAVING сравниваем её с общей средней выручкой за сделку по ВСЕМ сделкам 
-- Округляем выручку вниз до целого FLOOR() и сортируем по возрастанию.

SELECT 
    CONCAT(e.first_name, ' ', e.last_name) AS seller,
    FLOOR(AVG(p.price * s.quantity)) AS average_income
FROM sales s
JOIN employees e ON e.employee_id = s.sales_person_id
JOIN products  p ON p.product_id  = s.product_id
GROUP BY e.employee_id, e.first_name, e.last_name
HAVING AVG(p.price * s.quantity) < (
    SELECT AVG(p2.price * s2.quantity)
    FROM sales s2
    JOIN products p2 ON p2.product_id = s2.product_id
)
ORDER BY average_income ASC;


Третий отчёт - выручка по дням недели для каждого продавца (day_of_the_week_income.csv)

-- LOWER(TO_CHAR(sale_date,'FMDay')) даёт день недели в нижнем регистре (monday...).
-- EXTRACT(ISODOW FROM sale_date) = порядковый номер дня (1=пн ... 7=вс) 
-- Округляем выручку вниз до целого FLOOR().

SELECT 
    CONCAT(e.first_name, ' ', e.last_name) AS seller,
    LOWER(TO_CHAR(s.sale_date, 'FMDay')) AS day_of_week,
    FLOOR(SUM(p.price * s.quantity)) AS income
FROM sales s
JOIN employees e ON e.employee_id = s.sales_person_id
JOIN products  p ON p.product_id  = s.product_id
GROUP BY e.employee_id, e.first_name, e.last_name,
         LOWER(TO_CHAR(s.sale_date, 'FMDay')),
         EXTRACT(ISODOW FROM s.sale_date)
ORDER BY EXTRACT(ISODOW FROM s.sale_date) ASC, seller ASC;


Анализ покупателей 

-- Первый отчет - количество покупателей в разных возрастных группах: 16-25, 26-40 и 40+ (age_groups.csv). 
-- Группируем покупателей по возрастным категориям и считаем количество в каждой. 
-- Результат сортируется по возрастной группе по возрастанию. (GROUP BY age_category ORDER BY age_category)

SELECT
    CASE
        WHEN age BETWEEN 16 AND 25 THEN '16-25'
        WHEN age BETWEEN 26 AND 40 THEN '26-40'
        ELSE '40+'
    END AS age_category,
    COUNT(*) AS age_count
FROM customers
GROUP BY age_category
ORDER BY age_category;

-- Во втором отчете предоставлены данные по количеству уникальных покупателей и выручке, которую они принесли (customers_by_month.csv). 
-- Для каждого месяца (в формате ГОД-МЕСЯЦ) считаем: количество уникальных покупателей (DISTINCT customer_id); общую выручку (SUM(quantity * price))
-- Округляем выручку до 2 знаков после запятой.
-- Результат сортируется по месяцу по возрастанию.

SELECT
    TO_CHAR(s.sale_date, 'YYYY-MM') AS selling_month,
    COUNT(DISTINCT s.customer_id)   AS total_customers,
    ROUND(SUM(s.quantity * p.price), 2) AS income
FROM sales s
JOIN products p ON s.product_id = p.product_id
GROUP BY selling_month
ORDER BY selling_month;


-- Третий отчет следует составить о покупателях, первая покупка которых была в ходе проведения акций (акционные товары отпускали со стоимостью равной 0) (special_offer.csv).
-- Находим для каждого покупателя его самую раннюю дату покупки.
-- Затем проверяем, была ли эта первая покупка совершена с товаром ценой 0.
-- Выводим имя покупателя, дату покупки и имя продавца.
-- Результат сортируется по customer_id.

SELECT
    c.first_name || ' ' || c.last_name                          AS customer,
    first_sale.sale_date                                        AS sale_date,
    e.first_name || ' ' || e.last_name                          AS seller
FROM customers c
JOIN (
    SELECT
        customer_id,
        MIN(sale_date) AS sale_date
    FROM sales
    GROUP BY customer_id
) first_sale ON c.customer_id = first_sale.customer_id
JOIN sales s
    ON  s.customer_id  = first_sale.customer_id
    AND s.sale_date    = first_sale.sale_date
JOIN products p ON s.product_id = p.product_id
JOIN employees e ON s.sales_person_id = e.employee_id
WHERE p.price = 0
ORDER BY c.customer_id;



