USE crowdfunding_db;
show tables;

select * from projects;

# Q.1. Convert Epoch Date → Natural Date

ALTER TABLE projects
ADD COLUMN created_date DATE,
ADD COLUMN deadline_date DATE,
ADD COLUMN updated_date DATE,
ADD COLUMN state_changed_date DATE,
ADD COLUMN successful_date DATE,
ADD COLUMN launched_date DATE;

UPDATE projects
SET
created_date       = DATE(FROM_UNIXTIME(created_at)),
launched_date      = DATE(FROM_UNIXTIME(launched_at)),
updated_date      = DATE(FROM_UNIXTIME(updated_at)),
deadline_date      = DATE(FROM_UNIXTIME(deadline)),
state_changed_date = DATE(FROM_UNIXTIME(state_changed_at));
    
UPDATE projects
SET
successful_AT = CASE
WHEN successful_at IS NULL OR successful_at = 0 THEN NULL
ELSE DATE(FROM_UNIXTIME(successful_at))
END;
--------------------------------------------------------------------------------------------------------
# Q.2 Calendar Table

SELECT 
  MIN(created_date) AS min_date,
  MAX(created_date) AS max_date
FROM projects;

CREATE TABLE calendar ( date DATE PRIMARY KEY);

INSERT INTO calendar (date)
SELECT DATE_ADD(min_date, INTERVAL n DAY)
FROM (
    SELECT @row := @row + 1 AS n
    FROM information_schema.tables,
         (SELECT @row := -1) r
) numbers
JOIN (
    SELECT 
      MIN(created_date) AS min_date,
      MAX(created_date) AS max_date
    FROM projects
) d
WHERE DATE_ADD(min_date, INTERVAL n DAY) <= max_date;

ALTER TABLE calendar
ADD year INT,
ADD monthno INT,
ADD monthfullname VARCHAR(15),
ADD quarter VARCHAR(2),
ADD yearmonth VARCHAR(10),
ADD weekdayno INT,
ADD weekdayname VARCHAR(10),
ADD financialmonth VARCHAR(5),
ADD financialquarter VARCHAR(5);

UPDATE calendar
SET
  year = YEAR(date),
  monthno = MONTH(date),
  monthfullname = MONTHNAME(date),
  quarter = CONCAT('Q', QUARTER(date)),
  yearmonth = DATE_FORMAT(date, '%Y-%b'),
  weekdayno = WEEKDAY(date) + 1,
  weekdayname = DAYNAME(date),

  financialmonth =
    CASE
      WHEN MONTH(date) >= 4 THEN CONCAT('FM', MONTH(date) - 3)
      ELSE CONCAT('FM', MONTH(date) + 9)
    END,

  financialquarter =
    CASE
      WHEN MONTH(date) BETWEEN 4 AND 6 THEN 'FQ1'
      WHEN MONTH(date) BETWEEN 7 AND 9 THEN 'FQ2'
      WHEN MONTH(date) BETWEEN 10 AND 12 THEN 'FQ3'
      ELSE 'FQ4'
    END;

SELECT * FROM calendar
LIMIT 10;
-----------------------------------------------------------------------------------------------------------
# Q.3 Data Modeling

ALTER TABLE projects
ADD COLUMN created_dt DATE;

SET SQL_SAFE_UPDATES =0;

UPDATE projects
SET created_dt = DATE(created_date);

SELECT
  p.ProjectID,
  p.name,
  c.year,
  c.monthfullname,
  c.financialquarter
FROM projects p
JOIN calendar c
  ON p.created_dt = c.date;
------------------------------------------------------------------------------------------------------
  # Q.4 Convert Goal into USD

SELECT DISTINCT currency
FROM projects;

ALTER TABLE projects
ADD COLUMN goal_usd DECIMAL(15,2);

UPDATE projects
SET goal_usd =
  CASE currency
    WHEN 'USD' THEN goal * 1
    WHEN 'GBP' THEN goal * 1.30
    WHEN 'EUR' THEN goal * 1.10
    WHEN 'CAD' THEN goal * 0.75
    WHEN 'AUD' THEN goal * 0.70
    ELSE goal
  END;

SELECT
  goal,
  currency,
  goal_usd
FROM projects;
------------------------------------------------------------------------------------------------------
# Q.5 Projects Overview KPI

# 1. Projects by outcome
SELECT state, 
COUNT(*) AS total_projects
FROM projects
GROUP BY state;

# 2. Projects by location
SELECT country, 
COUNT(*) AS total_projects
FROM projects
GROUP BY country;

# 3.Projects by category
SELECT category_id, 
COUNT(*) AS total_projects
FROM projects
GROUP BY category_id;

# 4. Projects by Year / Quarter / Month
SELECT
  c.year,
  c.quarter,
  c.monthfullname,
  COUNT(p.ProjectID) AS total_projects
FROM projects p
JOIN calendar c
ON DATE(FROM_UNIXTIME(p.created_at)) = c.date
GROUP BY c.year, c.quarter, c.monthfullname;
-------------------------------------------------------------------------------------------------------
#Q6. Successful Projects

# 1.Amount raised
SELECT
  SUM(pledged) AS total_amount_raised
FROM projects
WHERE state = 'successful';

#2. Number of backers
SELECT
  SUM(backers_count) AS total_backers
FROM projects
WHERE state = 'successful';

#3. Avg number of days for success
SELECT
  AVG(DATEDIFF(deadline_date, launched_date)) AS avg_project_duration_days
FROM projects
WHERE state = 'successful';
-----------------------------------------------------------------------------------------------------
# Q.7 Top Successful Projects

#1. By backers
SELECT name, backers_count
FROM projects
WHERE state = 'successful'
ORDER BY backers_count DESC
LIMIT 10;

#2. By amount raised
SELECT
  name,
  pledged AS amount_raised
FROM projects
WHERE state = 'successful'
ORDER BY pledged DESC
LIMIT 10;
--------------------------------------------------------------------------------------------------------
#Q8 Percentage of Successful Projects overall

#1 Successful Projects overall
SELECT
(SUM(state='successful') * 100.0 / COUNT(*)) AS success_percentage
FROM projects;

#2 Projects  by Category
SELECT
category_id,
(SUM(state='successful') * 100.0 / COUNT(*)) AS success_percentage
FROM projects
GROUP BY category_id;

#3 Project By Year / Month
SELECT
c.year,
c.monthfullname,
(SUM(p.state='successful') * 100.0 / COUNT(*)) AS success_percentage
FROM projects p
JOIN calendar c
ON DATE(FROM_UNIXTIME(p.created_at)) = c.date
GROUP BY c.year, c.monthfullname;

#4 Project By goal range
	SELECT
  CASE
    WHEN goal_usd < 10000 THEN '0 - 10K'
    WHEN goal_usd BETWEEN 10000 AND 49999 THEN '10K - 50K'
    WHEN goal_usd BETWEEN 50000 AND 99999 THEN '50K - 100K'
    ELSE '100K+'
  END AS goal_range,
  ROUND(
    SUM(CASE WHEN state = 'successful' THEN 1 ELSE 0 END) * 100.0
    / COUNT(*),
  2) AS success_percentage
FROM projects
GROUP BY goal_range
ORDER BY goal_range;