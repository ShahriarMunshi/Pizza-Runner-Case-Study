USE pizza_runner;

-- --------------------------------------------------------Data cleaning------------------------------------------------------------------
SET SQL_SAFE_UPDATES=0;

UPDATE customer_orders
SET
    exclusions=CASE WHEN exclusions IN('','null') THEN NULL ELSE exclusions END,
    extras=CASE WHEN extras IN('','null') THEN NULL ELSE extras END;
SELECT*FROM customer_orders;

UPDATE runner_orders
SET
    pickup_time=CASE WHEN pickup_time LIKE '%null%' THEN NULL ELSE pickup_time END,
    distance=CASE WHEN distance LIKE '%null%' THEN NULL ELSE TRIM(REPLACE(distance,'km','')) END,
    duration=CASE  WHEN duration LIKE '%null%' THEN NULL
					WHEN duration LIKE '%minutes%' THEN TRIM(REPLACE(duration,'minutes','')) 
					WHEN duration LIKE '%minute%' THEN TRIM(REPLACE(duration,'minute','')) 
                    WHEN duration LIKE '%mins%' THEN TRIM(REPLACE(duration,'mins','')) 
                    ELSE duration END,
	cancellation= CASE WHEN cancellation IN ('','null') THEN NULL ELSE TRIM(cancellation) END;
SELECT*FROM runner_orders;

ALTER TABLE runner_orders
MODIFY COLUMN pickup_time DATETIME,
MODIFY COLUMN distance DECIMAL(5,1),
MODIFY COLUMN duration INT;

SET SQL_SAFE_UPDATES=1;
-- -------------------------------------------------------------------------------------------------------------------------------
-- ------------------------------------------------------- A. Pizza Metrics ----------------------------------------------------------------------
-- How many pizzas were ordered?
SELECT
	COUNT(*) AS pizzas_ordered
FROM customer_orders co;

-- How many unique customer orders were made?
SELECT
	COUNT(DISTINCT order_id) AS unique_orders
FROM customer_orders;

-- How many successful orders were delivered by each runner?
SELECT
	COUNT(*) AS successful_orders
FROM runner_orders 
WHERE cancellation IS NULL;

-- How many of each type of pizza was delivered?
SELECT
	co.pizza_id,
    pn.pizza_name,
    COUNT(co.order_id) AS pizzas_delivered
FROM customer_orders co
	LEFT JOIN runner_orders ro
		ON co.order_id=ro.order_id
	LEFT JOIN pizza_names pn
		ON co.pizza_id=pn.pizza_id
WHERE ro.cancellation IS NULL
GROUP BY 1,2;

-- How many Vegetarian and Meatlovers were ordered by each customer?
SELECT
	co.customer_id,
    COUNT(CASE WHEN co.pizza_id=1 THEN co.pizza_id ELSE NULL END) AS meatlovers_ordered,
    COUNT(CASE WHEN co.pizza_id=2 THEN co.pizza_id ELSE NULL END) AS vegetarian_ordered
FROM customer_orders co
GROUP BY 1;

-- What was the maximum number of pizzas delivered in a single order?
SELECT
	co.order_id,
    COUNT(co.pizza_id) AS pizza_ordered
FROM customer_orders co
	LEFT JOIN runner_orders ro
		ON co.order_id=ro.order_id
WHERE ro.cancellation IS NULL
GROUP BY 1
ORDER BY 2 DESC
LIMIT 1;

-- For each customer, how many delivered pizzas had at least 1 change and how many had no changes?
SELECT
	co.customer_id,
    SUM(CASE WHEN co.exclusions IS NOT NULL OR co.extras IS NOT NULL THEN 1 ELSE 0 END) AS pizzas_with_changes,
    SUM(CASE WHEN co.exclusions IS NULL AND co.extras IS NULL THEN 1 ELSE 0 END) AS pizzas_with_no_changes
FROM customer_orders co
	LEFT JOIN runner_orders ro
		ON co.order_id=ro.order_id
WHERE ro.cancellation IS NULL
GROUP BY 1;

-- How many pizzas were delivered that had both exclusions and extras?
SELECT
	SUM(CASE WHEN co.extras IS NOT NULL AND co.exclusions IS NOT NULL THEN 1 ELSE 0 END) AS both_extras_and_exclusions
FROM customer_orders co
	LEFT JOIN runner_orders ro
		ON co.order_id=ro.order_id
WHERE ro.cancellation IS NULL;

-- What was the total volume of pizzas ordered for each hour of the day?
SELECT
	HOUR(order_time) AS 'hour',
    COUNT(order_id) AS orders
FROM customer_orders co
GROUP BY 1
ORDER BY 1;

-- What was the volume of orders for each day of the week?
SELECT
	DAYNAME(order_time) AS day_of_week,
    COUNT(order_id) AS orders
FROM customer_orders co
GROUP BY 1,DAYOFWEEK(order_time)
ORDER BY DAYOFWEEK(order_time);
-- ----------------------------------------------------------------------------------------------------------------------------
-- ----------------------------------------------B. Runner and Customer Experience---------------------------------------------

-- How many runners signed up for each 1 week period? (i.e. week starts 2021-01-01)
SELECT
	FLOOR(DATEDIFF(registration_date,'2021-01-01')/7)+1 AS week_num,
    COUNT(runner_id) runners_registered
FROM runners
GROUP BY 1;

-- What was the average time in minutes it took for each runner to arrive at the Pizza Runner HQ to pickup the order?
WITH avg_time AS (
    SELECT
        runner_id,
        ROUND(AVG(TIMESTAMPDIFF(MINUTE, order_time, pickup_time)), 2) AS avg_time_min
    FROM (
        SELECT DISTINCT 
            ro.runner_id, 
            co.order_id, 
            co.order_time, 
            ro.pickup_time
        FROM customer_orders co
        LEFT JOIN runner_orders ro
            ON co.order_id = ro.order_id
        WHERE ro.pickup_time IS NOT NULL 
    ) AS unique_orders
    GROUP BY runner_id
)

SELECT
    runners.runner_id,
    avg_time.avg_time_min
FROM runners
LEFT JOIN avg_time
    ON runners.runner_id = avg_time.runner_id;        
    
-- Is there any relationship between the number of pizzas and how long the order takes to prepare?
WITH pizza_count AS
(SELECT
	co.order_id,
    co.order_time,
    COUNT(co.pizza_id) AS total_pizzas
FROM customer_orders co
	LEFT JOIN runner_orders ro
		ON co.order_id=ro.order_id
WHERE ro.pickup_time IS NOT NULL
GROUP BY 1,2)

SELECT
     pizza_count.total_pizzas,
     ROUND(AVG(TIMESTAMPDIFF(MINUTE,order_time,ro.pickup_time)),2) AS avg_prep_time_minute
FROM pizza_count
	INNER JOIN runner_orders ro
		ON pizza_count.order_id=ro.order_id
GROUP BY 1
ORDER BY 2 DESC;

--  What was the average distance travelled for each customer
SELECT 
    customer_id, 
    ROUND(AVG(distance), 2) AS avg_distance
FROM (
    SELECT DISTINCT 
        co.customer_id, 
        co.order_id, 
        ro.distance
    FROM customer_orders co
		LEFT JOIN runner_orders ro
			ON co.order_id = ro.order_id
    WHERE ro.pickup_time IS NOT NULL 
) AS unique_trips
GROUP BY customer_id;

-- What was the difference between the longest and shortest delivery times for all orders?

SELECT 
    MAX(duration) AS longest_delivery,
    MIN(duration) AS shortest_delivery,
    MAX(duration) - MIN(duration) AS delivery_time_difference
FROM runner_orders
WHERE duration IS NOT NULL; 

-- What was the average speed for each runner for each delivery and do you notice any trend for these values?

SELECT
	ro.order_id,
    ro.runner_id,
    ro.distance AS distance_km,
    ro.duration AS duration_minute,
    ROUND((ro.distance/(ro.duration/60)),2) AS 'avg_speed_km/h'
FROM runner_orders ro
WHERE ro.pickup_time IS NOT NULL
ORDER BY 5 DESC;

-- What is the successful delivery percentage for each runner?

SELECT
	runner_id,
    COUNT(order_id) AS orders_given,
    COUNT(CASE WHEN pickup_time IS NOT NULL THEN order_id ELSE NULL END) AS orders_delivered,
    ROUND((COUNT(CASE WHEN pickup_time IS NOT NULL THEN order_id ELSE NULL END)/COUNT(order_id))*100,2) AS success_rate_pct
FROM runner_orders
GROUP BY 1;

-- ----------------------------------------------C. Ingredient Optimisation --------------------------------------------------------------------------

-- What are the standard ingredients for each pizza?

WITH topping_list AS
(SELECT
	pn.pizza_name,
    pt.topping_name
FROM pizza_names pn
	LEFT JOIN pizza_recipes pr
		ON pn.pizza_id=pr.pizza_id
	LEFT JOIN pizza_toppings pt
		ON FIND_IN_SET(pt.topping_id,REPLACE(pr.toppings,' ',''))>0
        )
SELECT
	pizza_name,
    GROUP_CONCAT(topping_name ORDER BY topping_name SEPARATOR ', ') AS toppings
FROM topping_list
GROUP BY pizza_name;

-- What was the most commonly added extra

SELECT
    pt.topping_name,
    COUNT(order_id) AS order_count
FROM customer_orders co
	LEFT JOIN pizza_toppings pt
		ON FIND_IN_SET(pt.topping_id,REPLACE(co.extras,' ',''))>0
WHERE pt.topping_name IS NOT NULL
GROUP BY 1
ORDER BY order_count DESC
LIMIT 1;

-- What was the most common exclusion

SELECT
    pt.topping_name,
    COUNT(order_id) AS order_count
FROM customer_orders co
	LEFT JOIN pizza_toppings pt
		ON FIND_IN_SET(pt.topping_id,REPLACE(co.exclusions,' ',''))>0
WHERE pt.topping_name IS NOT NULL
GROUP BY 1
ORDER BY order_count DESC
LIMIT 1;

/*Generate an order item for each record in the customers_orders table in the format
of one of the following:
Meat Lovers
Meat Lovers - Exclude Beef
Meat Lovers - Extra Bacon
Meat Lovers - Exclude Cheese, Bacon - Extra Mushroom, Peppers*/

WITH order_record AS
(SELECT
	order_id,
    pn.pizza_name,
    co.exclusions,
    co.extras,
    ROW_NUMBER() OVER(ORDER BY order_id) AS row_num
FROM customer_orders co
	LEFT JOIN pizza_names pn
		ON co.pizza_id=pn.pizza_id),

exclusion_list AS
(SELECT
	row_num,
    order_id,
    pizza_name,
    exclusions,
    GROUP_CONCAT(pt.topping_name ORDER BY pt.topping_name SEPARATOR ', ') AS exclusion_names
FROM order_record 
	LEFT JOIN pizza_toppings pt
		ON FIND_IN_SET(pt.topping_id,REPLACE(exclusions,' ',''))
GROUP BY 1,2,3,4),

extra_list AS
(SELECT
	row_num,
    order_id,
    pizza_name,
    extras,
    GROUP_CONCAT(pt.topping_name ORDER BY pt.topping_name SEPARATOR ', ') AS extra_names
FROM order_record 
	LEFT JOIN pizza_toppings pt
		ON FIND_IN_SET(pt.topping_id,REPLACE(extras,' ',''))
GROUP BY 1,2,3,4)

SELECT
	order_record.row_num,
    order_record.order_id,
    order_record.pizza_name,
    order_record.exclusions,
    order_record.extras,
    CONCAT_WS(' - ',order_record.pizza_name,
				CASE WHEN exclusion_names IS NOT NULL THEN CONCAT('Exclude ',exclusion_names)
                ELSE NULL END,
                CASE WHEN extra_names IS NOT NULL THEN CONCAT('Extra ',extra_names)
                ELSE NULL END) AS 'full_recipe'
FROM order_record
	LEFT JOIN exclusion_list 
		ON order_record.row_num=exclusion_list.row_num
	LEFT JOIN extra_list
		ON order_record.row_num=extra_list.row_num;
        
/* Generate an alphabetically ordered comma separated ingredient list for each pizza
order from the customer_orders table and add a 2x in front of any relevant
ingredients
For example: "Meat Lovers: 2xBacon, Beef, ... , Salami"
*/

WITH order_record AS
(SELECT
	co.order_id,
    co.pizza_id,
    pizza_name,
    co.exclusions,
    co.extras,
    ROW_NUMBER() OVER(ORDER BY co.order_id) AS row_num
FROM customer_orders co
	LEFT JOIN pizza_names pn
		ON co.pizza_id=pn.pizza_id),

exclusion_list AS
(SELECT
	row_num,
    order_id,
    exclusions,
    pt.topping_id,
    pt.topping_name AS exclusion_name
FROM order_record
	LEFT JOIN pizza_toppings pt
		ON FIND_IN_SET(pt.topping_id,REPLACE(exclusions,' ',''))
        ),

extra_list AS
(SELECT
	row_num,
    order_id,
    order_record.pizza_id,
    extras,
    pt.topping_id,
    pt.topping_name AS extra_name
FROM order_record
	LEFT JOIN pizza_toppings pt
		ON FIND_IN_SET(pt.topping_id,REPLACE(extras,' ',''))
        ),
        
item_list AS        
(SELECT
	row_num,
    order_id,
    order_record.pizza_id,
    pt.topping_id,
    pt.topping_name AS items
FROM order_record
	LEFT JOIN pizza_recipes pr
		ON order_record.pizza_id=pr.pizza_id
	LEFT JOIN pizza_toppings pt
		ON FIND_IN_SET(pt.topping_id,REPLACE(pr.toppings,' ',''))
	),

final_items AS
(SELECT
	item_list.row_num,
    item_list.order_id,
    item_list.pizza_id,
    item_list.items
FROM item_list
	LEFT JOIN exclusion_list
		ON item_list.row_num=exclusion_list.row_num AND item_list.topping_id=exclusion_list.topping_id
WHERE exclusion_name IS NULL
UNION ALL
SELECT
	row_num,
    order_id,
    pizza_id,
    extra_name
FROM extra_list),

item_count AS
(SELECT
	items,
    row_num,
    COUNT(*) AS times_used
FROM final_items
WHERE items IS NOT NULL
GROUP BY items,row_num
ORDER BY row_num,items)

SELECT
	item_count.row_num,
    order_record.order_id,
    pn.pizza_name,
    CONCAT(pn.pizza_name,': ',
			GROUP_CONCAT(
				CASE WHEN item_count.times_used>1 THEN CONCAT(item_count.times_used,' X ',item_count.items)
					ELSE item_count.items END 
				ORDER BY item_count.items
                SEPARATOR ', ')) AS final_recipe
FROM item_count
	LEFT JOIN order_record
		ON item_count.row_num=order_record.row_num
	LEFT JOIN pizza_names pn
		ON order_record.pizza_id=pn.pizza_id
GROUP BY item_count.row_num,order_record.order_id,pn.pizza_name;

-- What is the total quantity of each ingredient used in all delivered pizzas sorted by most frequent first?

WITH delivered_pizzas AS 
(SELECT
	co.order_id,
    co.pizza_id,
    pr.toppings,
    co.exclusions,
    co.extras,
    ROW_NUMBER() OVER(ORDER BY co.order_id) AS row_num
FROM customer_orders co
	LEFT JOIN runner_orders ro
		ON co.order_id=ro.order_id
	LEFT JOIN pizza_recipes pr
		ON co.pizza_id=pr.pizza_id
WHERE ro.pickup_time IS NOT NULL),

recipe_item AS(
SELECT 
	dp.row_num,
    dp.order_id,
    dp.pizza_id,
    pt.topping_name
FROM delivered_pizzas dp
	LEFT JOIN pizza_toppings pt
		ON FIND_IN_SET(pt.topping_id, REPLACE(dp.toppings,' ',''))
        ),
        
exclusion_list AS(        
SELECT
	dp.row_num,
    dp.order_id,
    dp.exclusions,
    pt.topping_name AS exclusion_toppings
FROM delivered_pizzas dp
	LEFT JOIN pizza_toppings pt
		ON FIND_IN_SET(pt.topping_id,REPLACE(dp.exclusions,' ',''))
        ),
        
extra_list AS(
SELECT
	dp.row_num,
    dp.order_id,
    dp.pizza_id,
    dp.extras,
    pt.topping_name AS extra_topping
FROM delivered_pizzas dp
	LEFT JOIN pizza_toppings pt
		ON FIND_IN_SET(pt.topping_id,REPLACE(dp.extras,' ',''))
        ),

final_items AS        
(SELECT
	ri.row_num,
    ri.order_id,
    ri.pizza_id,
    ri.topping_name
FROM recipe_item ri
	LEFT JOIN exclusion_list el
		ON ri.row_num=el.row_num AND ri.topping_name=el.exclusion_toppings
WHERE el.exclusion_toppings IS NULL

UNION ALL

SELECT
	exl.row_num,
    exl.order_id,
    exl.pizza_id,
    exl.extra_topping
FROM extra_list exl 
)

SELECT
	fi.topping_name,
    COUNT(*) AS times_used
FROM final_items fi
WHERE fi.topping_name IS NOT NULL
GROUP BY fi.topping_name
ORDER BY times_used DESC;

-- -------------------------------------------------------------------Pricing & Ratings------------------------------------------------------------------------------

-- If a Meat Lovers pizza costs $12 and Vegetarian costs $10 and there were no charges for changes - how much money has Pizza Runner made so far if there are no delivery fees?

SELECT
    pn.pizza_name,
    SUM(CASE WHEN co.pizza_id=1 THEN 12 ELSE 10 END) AS revenue
FROM customer_orders co
	LEFT JOIN runner_orders ro
		ON co.order_id=ro.order_id
	LEFT JOIN pizza_names pn
		ON co.pizza_id=pn.pizza_id
WHERE ro.pickup_time IS NOT NULL
GROUP BY pn.pizza_name WITH ROLLUP;

/*What if there was an additional $1 charge for any pizza extras?
Add cheese is $1 extra
*/

WITH pizza_orders AS 
(SELECT
	co.order_id,
    co.pizza_id,
    LENGTH(REPLACE(co.extras,',',''))-LENGTH(REPLACE(co.extras,', ',''))+1 AS extras_used
FROM customer_orders co
	LEFT JOIN runner_orders ro
		ON co.order_id=ro.order_id
WHERE ro.pickup_time IS NOT NULL),

price_list AS
(SELECT
	po.order_id,
    po.pizza_id,
    CASE WHEN pizza_id=1 AND extras_used IS NOT NULL THEN (12 + extras_used) 
		WHEN pizza_id=2 AND extras_used IS NOT NULL THEN (10 + extras_used) 
        WHEN pizza_id=1 AND extras_used IS NULL THEN 12
        WHEN pizza_id=2 AND extras_used IS NULL THEN 10 END AS price
FROM pizza_orders po)

SELECT
	pn.pizza_name,
    SUM(price) AS revenue
FROM price_list pl
	LEFT JOIN pizza_names pn
		ON pl.pizza_id=pn.pizza_id
GROUP BY pn.pizza_name WITH ROLLUP;

/*The Pizza Runner team now wants to add an additional ratings system that allows
customers to rate their runner, how would you design an additional table for this new
dataset - generate a schema for this new table and insert your own data for ratings for
each successful customer order between 1 to 5
*/

DROP TABLE IF EXISTS runner_rating;
CREATE TABLE runner_rating (
	order_id INT,
    runner_id INT,
    rating INT
);

INSERT INTO runner_rating (order_id, runner_id, rating)
VALUES
(1,1,4),
(2,1,5),
(3,1,4),
(4,2,5),
(5,3,5),
(7,2,5),
(8,2,5),
(10,1,4);

SELECT*FROM runner_rating;

/* Using your newly generated table - can you join all of the information together to
form a table which has the following information for successful deliveries?
customer_id
order_id
runner_id
rating
order_time
pickup_time
Time between order and pickup
Delivery duration
Average speed
Total number of pizzas*/

SELECT
	co.customer_id,
    co.order_id,
    ro.runner_id,
    rr.rating,
    co.order_time,
    ro.pickup_time,
    TIMESTAMPDIFF(MINUTE,co.order_time,ro.pickup_time) AS time_between_order_and_pickup,
    ro.duration AS delivery_duration,
    ROUND(ro.distance/(ro.duration/60),2) AS avg_speed_kmph,
    COUNT(*) AS total_pizzas
FROM customer_orders co
	LEFT JOIN runner_orders ro
		ON co.order_id=ro.order_id
	LEFT JOIN runner_rating rr
		ON ro.runner_id=rr.runner_id AND ro.order_id=rr.order_id
WHERE ro.pickup_time IS NOT NULL
GROUP BY 1,2,3,4,5,6,7,8,9;

/*If a Meat Lovers pizza was $12 and Vegetarian $10 fixed prices with no cost for extras
and each runner is paid $0.30 per kilometre traveled - how much money does Pizza
Runner have left over after these deliveries?*/

WITH bill AS
(SELECT
	co.order_id,
    SUM(CASE WHEN co.pizza_id=1 THEN 12 
			WHEN co.pizza_id=2 THEN 10 ELSE 0 END) AS revenue,
    ro.distance*0.3 AS delivery_cost
FROM customer_orders co
	LEFT JOIN runner_orders ro
		ON co.order_id=ro.order_id
WHERE ro.pickup_time IS NOT NULL
GROUP BY 1,3) 

SELECT
	SUM(revenue) AS total_revenue,
    SUM(delivery_cost) AS total_delivery_cost,
    SUM(revenue)-SUM(delivery_cost) AS total_profit
FROM bill
;
-- ----------------------------------------------Bonus Section----------------------------------------------------------------

/*If Danny wants to expand his range of pizzas - how would this impact the existing data
design? Write an INSERT statement to demonstrate what would happen if a new Supreme
pizza with all the toppings was added to the Pizza Runner menu?*/

INSERT INTO pizza_names(pizza_id,pizza_name) VALUES 
(3,'Supreme');

INSERT INTO pizza_recipes(pizza_id,toppings) VALUES
(3, '1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12');