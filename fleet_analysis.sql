-- ============================================================
-- FLEET OPERATIONS SQL PORTFOLIO
-- Author : [Your Name]
-- Stack  : SQLite (portable) | Translates to Snowflake / SQL Server / BigQuery
-- Data   : 200 vehicles | 160 drivers | 30K+ operational records | 2023-2024
-- ============================================================
-- BUSINESS CONTEXT
-- A logistics fleet is suspected to be overspending on reactive maintenance
-- and carrying underutilized vehicles across regions.  These queries support
-- the Fleet Operations & Safety teams in identifying cost-reduction levers,
-- readiness risks, and driver performance outliers — the same analytical
-- workflows used in airline ground-ops and large corporate fleet environments.
-- ============================================================


-- ============================================================
-- SECTION 1: FLEET READINESS & STATUS
-- ============================================================

-- Q01 | Fleet Readiness Summary by Region
-- Business Question: What percentage of our fleet is operational right now,
--   and which regions are most exposed to vehicle unavailability?
-- Impact: A 5% drop in readiness across 200 vehicles = 10 vehicles offline,
--   each costing ~$1,200/day in outsourced capacity.
-- ============================================================
SELECT
    region,
    COUNT(*)                                              AS total_vehicles,
    SUM(CASE WHEN status = 'Active' THEN 1 ELSE 0 END)   AS active,
    SUM(CASE WHEN status = 'In Maintenance' THEN 1 ELSE 0 END) AS in_maintenance,
    SUM(CASE WHEN status = 'Retired' THEN 1 ELSE 0 END)  AS retired,
    ROUND(
        100.0 * SUM(CASE WHEN status = 'Active' THEN 1 ELSE 0 END) / COUNT(*), 1
    )                                                     AS readiness_pct
FROM vehicles
GROUP BY region
ORDER BY readiness_pct ASC;


-- Q02 | Aging Fleet Risk: Vehicles Over 7 Years Old by Type
-- Business Question: Which vehicle types are we running past typical replacement
--   thresholds, and what is our exposure?
-- Impact: Vehicles >7 years have 2.3x higher reactive maintenance probability
--   (internal benchmark). Flags $X in deferred capital spend.
-- ============================================================
SELECT
    vehicle_type,
    COUNT(*)                              AS total,
    SUM(CASE WHEN (2024 - year) > 7 THEN 1 ELSE 0 END) AS over_7_years,
    ROUND(
        100.0 * SUM(CASE WHEN (2024 - year) > 7 THEN 1 ELSE 0 END) / COUNT(*), 1
    )                                     AS pct_aging,
    ROUND(AVG(2024 - year), 1)            AS avg_age_years
FROM vehicles
WHERE status != 'Retired'
GROUP BY vehicle_type
ORDER BY pct_aging DESC;


-- ============================================================
-- SECTION 2: MAINTENANCE COST ANALYSIS
-- ============================================================

-- Q03 | Reactive vs. Preventive Maintenance Cost Split
-- Business Question: What share of our maintenance spend is reactive (unplanned)?
--   Industry best practice is <25% reactive. Are we above that?
-- Impact: Every $1 spent on reactive maintenance costs ~3x vs. preventive
--   (parts premium + emergency labor + downtime). Quantifies the business case
--   for a preventive maintenance program investment.
-- ============================================================
SELECT
    CASE WHEN is_reactive = 1 THEN 'Reactive' ELSE 'Preventive' END AS maintenance_category,
    COUNT(*)                              AS event_count,
    ROUND(SUM(cost), 2)                   AS total_cost,
    ROUND(AVG(cost), 2)                   AS avg_cost_per_event,
    ROUND(SUM(downtime_hours), 1)         AS total_downtime_hrs,
    ROUND(
        100.0 * SUM(cost) / SUM(SUM(cost)) OVER (), 1
    )                                     AS pct_of_total_spend
FROM maintenance_logs
GROUP BY is_reactive
ORDER BY is_reactive DESC;


-- Q04 | Top 20 Most Expensive Vehicles (Total Maintenance Cost)
-- Business Question: Which specific vehicles are consuming disproportionate
--   maintenance budget? Are they candidates for early retirement?
-- Impact: If top 10 vehicles account for >30% of maintenance spend, retiring
--   or replacing them could free $X annually.
-- ============================================================
SELECT
    v.vehicle_id,
    v.make_model,
    v.vehicle_type,
    v.year,
    v.region,
    v.current_odometer,
    COUNT(m.maintenance_id)               AS total_events,
    ROUND(SUM(m.cost), 2)                 AS total_maint_cost,
    ROUND(SUM(m.downtime_hours), 1)       AS total_downtime_hrs,
    ROUND(SUM(CASE WHEN m.is_reactive=1 THEN m.cost ELSE 0 END), 2) AS reactive_cost,
    ROUND(
        100.0 * SUM(CASE WHEN m.is_reactive=1 THEN m.cost ELSE 0 END) / SUM(m.cost), 1
    )                                     AS reactive_cost_pct
FROM vehicles v
JOIN maintenance_logs m ON v.vehicle_id = m.vehicle_id
GROUP BY v.vehicle_id, v.make_model, v.vehicle_type, v.year, v.region, v.current_odometer
ORDER BY total_maint_cost DESC
LIMIT 20;


-- Q05 | Monthly Maintenance Cost Trend (2023 vs 2024 YoY)
-- Business Question: Is our maintenance spend trending up, down, or flat?
--   Are there seasonal spikes we should pre-budget for?
-- Impact: Identifies months requiring pre-positioned parts/labor spend,
--   enables 12-month rolling budget forecasting.
-- ============================================================
SELECT
    strftime('%Y', service_date)          AS year,
    strftime('%m', service_date)          AS month,
    COUNT(*)                              AS events,
    ROUND(SUM(cost), 2)                   AS total_cost,
    ROUND(AVG(cost), 2)                   AS avg_cost,
    ROUND(SUM(CASE WHEN is_reactive=1 THEN cost ELSE 0 END), 2) AS reactive_cost,
    ROUND(SUM(downtime_hours), 1)         AS total_downtime_hrs
FROM maintenance_logs
GROUP BY year, month
ORDER BY year, month;


-- ============================================================
-- SECTION 3: FUEL EFFICIENCY & COST ANALYSIS
-- ============================================================

-- Q06 | Fuel Cost Per Region With Seasonal Variance
-- Business Question: Which regions are spending most on fuel, and are our
--   Q3 summer costs materially higher than other quarters?
-- Impact: Fuel is typically 35-40% of fleet operating cost. A 5% reduction
--   in per-gallon cost through bulk purchasing agreements saves $X annually.
-- ============================================================
SELECT
    station_region,
    fuel_type,
    COUNT(*)                              AS fill_transactions,
    ROUND(SUM(gallons), 1)                AS total_gallons,
    ROUND(SUM(total_cost), 2)             AS total_fuel_cost,
    ROUND(AVG(price_per_gallon), 3)       AS avg_price_per_gallon,
    ROUND(MIN(price_per_gallon), 3)       AS min_price,
    ROUND(MAX(price_per_gallon), 3)       AS max_price
FROM fuel_logs
GROUP BY station_region, fuel_type
ORDER BY total_fuel_cost DESC;


-- Q07 | Vehicles With Anomalously High Fuel Consumption
-- Business Question: Which vehicles are burning significantly more fuel than
--   their peers of the same type? Possible causes: engine issues, idling, theft.
-- CTE pattern mirrors Snowflake/Databricks analytical layer design.
-- ============================================================
WITH vehicle_fuel AS (
    SELECT
        f.vehicle_id,
        v.make_model,
        v.vehicle_type,
        v.region,
        ROUND(SUM(f.total_cost), 2)       AS total_fuel_cost,
        ROUND(SUM(f.gallons), 1)          AS total_gallons,
        COUNT(f.fuel_id)                  AS fill_count
    FROM fuel_logs f
    JOIN vehicles v ON f.vehicle_id = v.vehicle_id
    GROUP BY f.vehicle_id, v.make_model, v.vehicle_type, v.region
),
type_benchmarks AS (
    SELECT
        vehicle_type,
        ROUND(AVG(total_fuel_cost), 2)    AS avg_cost_by_type,
        ROUND(AVG(total_gallons), 1)      AS avg_gallons_by_type
    FROM vehicle_fuel
    GROUP BY vehicle_type
)
SELECT
    vf.vehicle_id,
    vf.make_model,
    vf.vehicle_type,
    vf.region,
    vf.total_fuel_cost,
    tb.avg_cost_by_type                   AS peer_avg_cost,
    ROUND(vf.total_fuel_cost - tb.avg_cost_by_type, 2) AS cost_over_peer_avg,
    ROUND(
        100.0 * (vf.total_fuel_cost - tb.avg_cost_by_type) / tb.avg_cost_by_type, 1
    )                                     AS pct_above_peer
FROM vehicle_fuel vf
JOIN type_benchmarks tb ON vf.vehicle_type = tb.vehicle_type
WHERE vf.total_fuel_cost > tb.avg_cost_by_type * 1.40   -- 40% above peer avg
ORDER BY pct_above_peer DESC;


-- ============================================================
-- SECTION 4: DISPATCH PERFORMANCE & MISSION SUCCESS
-- ============================================================

-- Q08 | Mission Success Rate & Delay Profile by Region
-- Business Question: Which regions have the lowest mission success rates
--   and highest average delays? Where should ops managers focus first?
-- Impact: 1% improvement in mission success rate across 14,000 annual trips
--   = 140 additional successful dispatches, reducing customer SLA penalties.
-- ============================================================
SELECT
    origin_region,
    COUNT(*)                              AS total_trips,
    SUM(mission_success)                  AS successful_missions,
    ROUND(100.0 * SUM(mission_success) / COUNT(*), 2) AS success_rate_pct,
    ROUND(AVG(delay_minutes), 1)          AS avg_delay_min,
    ROUND(MAX(delay_minutes), 1)          AS max_delay_min,
    SUM(incident_flag)                    AS total_incidents,
    ROUND(100.0 * SUM(incident_flag) / COUNT(*), 2)   AS incident_rate_pct
FROM trips
GROUP BY origin_region
ORDER BY success_rate_pct ASC;


-- Q09 | Driver Performance Scorecard (Safety + Mission + Delay)
-- Business Question: Which drivers are consistently underperforming across
--   safety score, mission success, and on-time metrics? Flag for coaching.
-- Uses window functions — mirrors KPI scorecard logic in Power BI / Looker.
-- ============================================================
WITH driver_trip_stats AS (
    SELECT
        t.driver_id,
        COUNT(*)                          AS total_trips,
        SUM(t.mission_success)            AS successful,
        ROUND(100.0 * SUM(t.mission_success) / COUNT(*), 1) AS mission_success_pct,
        ROUND(AVG(t.delay_minutes), 1)    AS avg_delay_min,
        SUM(t.incident_flag)              AS incidents,
        ROUND(SUM(t.distance_miles), 0)   AS total_miles
    FROM trips t
    GROUP BY t.driver_id
)
SELECT
    d.driver_id,
    d.driver_name,
    d.license_class,
    d.region,
    d.safety_score,
    ds.total_trips,
    ds.mission_success_pct,
    ds.avg_delay_min,
    ds.incidents,
    ds.total_miles,
    -- Composite risk flag: safety score <70 AND success rate <85%
    CASE
        WHEN d.safety_score < 70 AND ds.mission_success_pct < 85 THEN 'HIGH RISK'
        WHEN d.safety_score < 80 OR  ds.mission_success_pct < 88 THEN 'MONITOR'
        ELSE 'GOOD STANDING'
    END                                   AS performance_tier,
    -- Rank within region
    RANK() OVER (
        PARTITION BY d.region
        ORDER BY d.safety_score * 0.5 + ds.mission_success_pct * 0.5 ASC
    )                                     AS risk_rank_in_region
FROM drivers d
JOIN driver_trip_stats ds ON d.driver_id = ds.driver_id
WHERE d.status = 'Active'
ORDER BY performance_tier, d.safety_score ASC;


-- ============================================================
-- SECTION 5: OPERATIONAL EFFICIENCY & UTILIZATION
-- ============================================================

-- Q10 | Vehicle Utilization Rate (Trips Per Active Day)
-- Business Question: Which vehicles are underutilized? Low-utilization assets
--   are candidates for pool reduction or redeployment to busier regions.
-- Impact: Eliminating 10 chronically underutilized vehicles saves ~$180K/year
--   in insurance, registration, and standing maintenance costs.
-- ============================================================
WITH vehicle_trip_counts AS (
    SELECT
        vehicle_id,
        COUNT(*)                          AS trip_count,
        ROUND(SUM(distance_miles), 0)     AS total_miles_dispatched,
        ROUND(AVG(distance_miles), 1)     AS avg_trip_distance,
        SUM(mission_success)              AS successful_trips
    FROM trips
    GROUP BY vehicle_id
)
SELECT
    v.vehicle_id,
    v.make_model,
    v.vehicle_type,
    v.region,
    v.year,
    COALESCE(vtc.trip_count, 0)           AS trip_count,
    COALESCE(vtc.total_miles_dispatched, 0) AS total_miles,
    COALESCE(vtc.avg_trip_distance, 0)    AS avg_trip_miles,
    -- Utilization tier based on trips over 2-year period (730 days)
    CASE
        WHEN COALESCE(vtc.trip_count, 0) = 0           THEN 'IDLE – No Trips'
        WHEN COALESCE(vtc.trip_count, 0) < 20          THEN 'UNDERUTILIZED'
        WHEN COALESCE(vtc.trip_count, 0) BETWEEN 20 AND 80 THEN 'MODERATE'
        ELSE 'HIGH UTILIZATION'
    END                                   AS utilization_tier
FROM vehicles v
LEFT JOIN vehicle_trip_counts vtc ON v.vehicle_id = vtc.vehicle_id
WHERE v.status = 'Active'
ORDER BY trip_count ASC;


-- Q11 | Total Cost of Ownership Per Vehicle (Maintenance + Fuel)
-- Business Question: What is the true operating cost per vehicle when we
--   combine maintenance AND fuel? Which vehicles exceed their economic life?
-- This is the CFO-level query — connects to capital planning conversations.
-- ============================================================
WITH maint_cost AS (
    SELECT vehicle_id,
           ROUND(SUM(cost), 2)            AS total_maint_cost,
           ROUND(SUM(downtime_hours), 1)  AS total_downtime_hrs
    FROM maintenance_logs
    GROUP BY vehicle_id
),
fuel_cost AS (
    SELECT vehicle_id,
           ROUND(SUM(total_cost), 2)      AS total_fuel_cost,
           ROUND(SUM(gallons), 1)         AS total_gallons
    FROM fuel_logs
    GROUP BY vehicle_id
),
trip_data AS (
    SELECT vehicle_id,
           COUNT(*)                       AS trips,
           ROUND(SUM(distance_miles), 0)  AS miles_dispatched
    FROM trips
    GROUP BY vehicle_id
)
SELECT
    v.vehicle_id,
    v.make_model,
    v.vehicle_type,
    v.year,
    (2024 - v.year)                       AS vehicle_age,
    v.region,
    v.acquisition_cost,
    COALESCE(mc.total_maint_cost, 0)      AS total_maint_cost,
    COALESCE(fc.total_fuel_cost, 0)       AS total_fuel_cost,
    COALESCE(mc.total_maint_cost,0) + COALESCE(fc.total_fuel_cost,0) AS total_opex,
    COALESCE(mc.total_downtime_hrs, 0)    AS total_downtime_hrs,
    COALESCE(td.trips, 0)                 AS total_trips,
    COALESCE(td.miles_dispatched, 0)      AS miles_dispatched,
    -- Cost per mile dispatched
    CASE WHEN COALESCE(td.miles_dispatched, 0) > 0
        THEN ROUND(
            (COALESCE(mc.total_maint_cost,0) + COALESCE(fc.total_fuel_cost,0))
            / td.miles_dispatched, 3)
        ELSE NULL
    END                                   AS opex_per_mile,
    -- Flag vehicles where opex > 50% of acquisition cost (economic life threshold)
    CASE
        WHEN (COALESCE(mc.total_maint_cost,0) + COALESCE(fc.total_fuel_cost,0))
             > v.acquisition_cost * 0.5
        THEN 'REVIEW FOR RETIREMENT'
        ELSE 'WITHIN THRESHOLD'
    END                                   AS retirement_flag
FROM vehicles v
LEFT JOIN maint_cost mc ON v.vehicle_id = mc.vehicle_id
LEFT JOIN fuel_cost  fc ON v.vehicle_id = fc.vehicle_id
LEFT JOIN trip_data  td ON v.vehicle_id = td.vehicle_id
ORDER BY total_opex DESC;


-- ============================================================
-- SECTION 6: DATA QUALITY & VALIDATION
-- ============================================================

-- Q12 | Data Quality Check: Orphaned Records & Referential Integrity
-- Business Question: Do we have maintenance or fuel records referencing
--   vehicle IDs that no longer exist in our master fleet table?
-- Context: This mirrors the validation checks built for Southwest Airlines
--   reporting pipelines — catching upstream ETL issues before they reach
--   dashboards and corrupt KPI calculations.
-- ============================================================
SELECT
    'maintenance_logs'                    AS source_table,
    COUNT(*)                              AS orphaned_records,
    'vehicle_id not in vehicles'          AS issue_description
FROM maintenance_logs m
WHERE NOT EXISTS (SELECT 1 FROM vehicles v WHERE v.vehicle_id = m.vehicle_id)

UNION ALL

SELECT
    'fuel_logs',
    COUNT(*),
    'vehicle_id not in vehicles'
FROM fuel_logs f
WHERE NOT EXISTS (SELECT 1 FROM vehicles v WHERE v.vehicle_id = f.vehicle_id)

UNION ALL

SELECT
    'trips – driver',
    COUNT(*),
    'driver_id not in drivers'
FROM trips t
WHERE NOT EXISTS (SELECT 1 FROM drivers d WHERE d.driver_id = t.driver_id)

UNION ALL

SELECT
    'trips – vehicle',
    COUNT(*),
    'vehicle_id not in vehicles'
FROM trips t
WHERE NOT EXISTS (SELECT 1 FROM vehicles v WHERE v.vehicle_id = t.vehicle_id);


-- Q13 | Stored Procedure Pattern: Monthly Fleet KPI Snapshot
-- Business Question: Generate a single-row KPI summary for any given month
--   for executive reporting and dashboard refresh pipelines.
-- Note: SQLite uses a CTE pattern here; in Snowflake/SQL Server this becomes
--   a stored procedure / parameterized view called by the BI layer.
-- ============================================================
WITH period AS (
    -- Change these two values to parameterize for any reporting month
    SELECT '2024-06-01' AS period_start, '2024-06-30' AS period_end
),
kpi_fleet AS (
    SELECT
        ROUND(100.0 * SUM(CASE WHEN status='Active' THEN 1 ELSE 0 END) / COUNT(*), 1)
        AS fleet_readiness_pct
    FROM vehicles
),
kpi_maint AS (
    SELECT
        COUNT(*)                          AS maint_events,
        ROUND(SUM(cost), 2)               AS maint_spend,
        ROUND(100.0 * SUM(is_reactive) / COUNT(*), 1) AS reactive_pct,
        ROUND(SUM(downtime_hours), 1)     AS downtime_hrs
    FROM maintenance_logs, period
    WHERE service_date BETWEEN period_start AND period_end
),
kpi_fuel AS (
    SELECT ROUND(SUM(total_cost), 2)      AS fuel_spend
    FROM fuel_logs, period
    WHERE fill_date BETWEEN period_start AND period_end
),
kpi_ops AS (
    SELECT
        COUNT(*)                          AS total_trips,
        ROUND(100.0 * SUM(mission_success) / COUNT(*), 2) AS mission_success_pct,
        ROUND(AVG(delay_minutes), 1)      AS avg_delay_min,
        SUM(incident_flag)                AS incidents
    FROM trips, period
    WHERE departure_date BETWEEN period_start AND period_end
)
SELECT
    (SELECT period_start FROM period)     AS reporting_month,
    kf.fleet_readiness_pct,
    km.maint_events,
    km.maint_spend,
    km.reactive_pct                       AS reactive_maint_pct,
    km.downtime_hrs,
    kfu.fuel_spend,
    km.maint_spend + kfu.fuel_spend       AS total_opex,
    ko.total_trips,
    ko.mission_success_pct,
    ko.avg_delay_min,
    ko.incidents
FROM kpi_fleet kf, kpi_maint km, kpi_fuel kfu, kpi_ops ko;


-- Q14 | Running 3-Month Rolling Average: Maintenance Cost Trend
-- Business Question: Smooth out month-to-month noise and see whether
--   our maintenance trajectory is truly improving or just fluctuating.
-- Uses window functions (LAG + AVG OVER) — standard in Snowflake / Databricks.
-- ============================================================
WITH monthly_spend AS (
    SELECT
        strftime('%Y-%m', service_date)   AS yr_month,
        ROUND(SUM(cost), 2)               AS monthly_maint_cost,
        ROUND(SUM(CASE WHEN is_reactive=1 THEN cost ELSE 0 END), 2) AS reactive_cost,
        COUNT(*)                          AS events
    FROM maintenance_logs
    GROUP BY yr_month
)
SELECT
    yr_month,
    monthly_maint_cost,
    reactive_cost,
    events,
    ROUND(AVG(monthly_maint_cost) OVER (
        ORDER BY yr_month
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
    ), 2)                                 AS rolling_3mo_avg_cost,
    ROUND(monthly_maint_cost - LAG(monthly_maint_cost, 1) OVER (ORDER BY yr_month), 2)
                                          AS mom_cost_change,
    ROUND(
        100.0 * (monthly_maint_cost - LAG(monthly_maint_cost,1) OVER (ORDER BY yr_month))
        / LAG(monthly_maint_cost,1) OVER (ORDER BY yr_month), 1
    )                                     AS mom_pct_change
FROM monthly_spend
ORDER BY yr_month;
