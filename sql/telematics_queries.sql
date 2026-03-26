-- ============================================================
-- Telematics & UBI Insurance Analytics
-- SQL Query Library (PostgreSQL)
-- ============================================================

-- ============================================================
-- 1. DRIVER PROFILE & RISK OVERVIEW
-- ============================================================

-- 1.1 Fleet telematics summary
SELECT
    COUNT(DISTINCT d.driver_id) AS total_drivers,
    COUNT(t.trip_id) AS total_trips,
    ROUND(AVG(t.trip_distance_miles)::NUMERIC, 2) AS avg_trip_distance,
    ROUND(AVG(t.max_speed_mph)::NUMERIC, 1) AS avg_max_speed,
    ROUND(AVG(t.harsh_braking_events)::NUMERIC, 2) AS avg_harsh_braking_per_trip,
    ROUND(AVG(t.harsh_acceleration_events)::NUMERIC, 2) AS avg_harsh_accel_per_trip,
    ROUND(AVG(t.night_driving_pct)::NUMERIC, 3) AS avg_night_driving_pct,
    ROUND(AVG(t.trip_risk_score)::NUMERIC, 2) AS avg_trip_risk_score,
    COUNT(DISTINCT c.claim_id) AS total_claims,
    ROUND(COUNT(DISTINCT c.claim_id)::NUMERIC / COUNT(DISTINCT d.driver_id) * 100, 1) AS claims_per_100_drivers
FROM drivers d
LEFT JOIN telematics_trips t ON d.driver_id = t.driver_id
LEFT JOIN claims c ON d.driver_id = c.driver_id;


-- 1.2 Driver-level aggregated telematics metrics
SELECT
    d.driver_id,
    d.age,
    d.gender,
    d.state,
    d.vehicle_type,
    d.annual_mileage_reported,
    d.prior_claims_3yr,
    COUNT(t.trip_id) AS total_trips,
    ROUND(SUM(t.trip_distance_miles)::NUMERIC, 1) AS total_miles_driven,
    ROUND(AVG(t.max_speed_mph)::NUMERIC, 1) AS avg_max_speed,
    ROUND(AVG(t.avg_speed_mph)::NUMERIC, 1) AS avg_speed,
    ROUND(SUM(t.harsh_braking_events)::NUMERIC, 0) AS total_harsh_braking,
    ROUND(SUM(t.harsh_acceleration_events)::NUMERIC, 0) AS total_harsh_accel,
    ROUND(SUM(t.sharp_cornering_events)::NUMERIC, 0) AS total_sharp_cornering,
    ROUND(AVG(t.night_driving_pct)::NUMERIC, 3) AS avg_night_driving_pct,
    ROUND(SUM(t.phone_use_events)::NUMERIC, 0) AS total_phone_use_events,
    ROUND(AVG(t.trip_risk_score)::NUMERIC, 2) AS avg_trip_risk_score,
    -- Odometer fraud flag: reported vs GPS miles deviation
    ROUND(ABS(SUM(t.odometer_miles) - SUM(t.gps_miles)) / NULLIF(SUM(t.odometer_miles), 0) * 100, 2)
        AS odometer_gps_deviation_pct,
    CASE WHEN COUNT(c.claim_id) > 0 THEN 1 ELSE 0 END AS had_claim
FROM drivers d
LEFT JOIN telematics_trips t ON d.driver_id = t.driver_id
LEFT JOIN claims c ON d.driver_id = c.driver_id
GROUP BY d.driver_id, d.age, d.gender, d.state, d.vehicle_type, d.annual_mileage_reported, d.prior_claims_3yr
ORDER BY avg_trip_risk_score DESC;


-- ============================================================
-- 2. RISK SEGMENTATION
-- ============================================================

-- 2.1 Driver risk tiers based on composite telematics score
WITH driver_metrics AS (
    SELECT
        d.driver_id,
        d.age,
        d.gender,
        d.vehicle_type,
        d.prior_claims_3yr,
        ROUND(AVG(t.trip_risk_score)::NUMERIC, 2) AS avg_risk_score,
        ROUND(AVG(t.night_driving_pct)::NUMERIC, 3) AS avg_night_pct,
        ROUND(AVG(t.max_speed_mph)::NUMERIC, 1) AS avg_max_speed,
        ROUND(SUM(t.harsh_braking_events)::NUMERIC, 0) / NULLIF(COUNT(t.trip_id), 0) AS harsh_braking_per_trip
    FROM drivers d
    JOIN telematics_trips t ON d.driver_id = t.driver_id
    GROUP BY d.driver_id, d.age, d.gender, d.vehicle_type, d.prior_claims_3yr
)
SELECT
    driver_id, age, gender, vehicle_type, prior_claims_3yr,
    avg_risk_score, avg_night_pct, avg_max_speed, harsh_braking_per_trip,
    CASE
        WHEN avg_risk_score <= 2.5 THEN 'Tier 1 — Safe'
        WHEN avg_risk_score <= 5.0 THEN 'Tier 2 — Moderate'
        WHEN avg_risk_score <= 7.5 THEN 'Tier 3 — High Risk'
        ELSE 'Tier 4 — Very High Risk'
    END AS risk_tier
FROM driver_metrics
ORDER BY avg_risk_score DESC;


-- 2.2 Claim rate by risk tier
WITH risk_tiers AS (
    SELECT
        d.driver_id,
        AVG(t.trip_risk_score) AS avg_risk_score,
        CASE
            WHEN AVG(t.trip_risk_score) <= 2.5 THEN 'Tier 1 — Safe'
            WHEN AVG(t.trip_risk_score) <= 5.0 THEN 'Tier 2 — Moderate'
            WHEN AVG(t.trip_risk_score) <= 7.5 THEN 'Tier 3 — High Risk'
            ELSE 'Tier 4 — Very High Risk'
        END AS risk_tier
    FROM drivers d
    JOIN telematics_trips t ON d.driver_id = t.driver_id
    GROUP BY d.driver_id
)
SELECT
    rt.risk_tier,
    COUNT(DISTINCT rt.driver_id) AS driver_count,
    COUNT(DISTINCT c.claim_id) AS claim_count,
    ROUND(COUNT(DISTINCT c.claim_id)::NUMERIC / COUNT(DISTINCT rt.driver_id) * 100, 1) AS claim_rate_pct,
    ROUND(AVG(c.claim_amount)::NUMERIC, 0) AS avg_claim_severity,
    ROUND(SUM(c.claim_amount)::NUMERIC, 0) AS total_claim_cost
FROM risk_tiers rt
LEFT JOIN claims c ON rt.driver_id = c.driver_id
GROUP BY rt.risk_tier
ORDER BY claim_rate_pct DESC;


-- 2.3 Driving behaviour by age group
SELECT
    CASE
        WHEN d.age < 25 THEN 'Under 25'
        WHEN d.age BETWEEN 25 AND 34 THEN '25–34'
        WHEN d.age BETWEEN 35 AND 49 THEN '35–49'
        WHEN d.age BETWEEN 50 AND 64 THEN '50–64'
        ELSE '65+'
    END AS age_group,
    COUNT(DISTINCT d.driver_id) AS drivers,
    ROUND(AVG(t.trip_risk_score)::NUMERIC, 2) AS avg_risk_score,
    ROUND(AVG(t.max_speed_mph)::NUMERIC, 1) AS avg_max_speed,
    ROUND(AVG(t.harsh_braking_events)::NUMERIC, 2) AS avg_harsh_braking,
    ROUND(AVG(t.night_driving_pct)::NUMERIC, 3) AS avg_night_driving_pct,
    ROUND(AVG(t.phone_use_events)::NUMERIC, 2) AS avg_phone_events,
    COUNT(DISTINCT c.claim_id) AS total_claims,
    ROUND(COUNT(DISTINCT c.claim_id)::NUMERIC / COUNT(DISTINCT d.driver_id) * 100, 1) AS claim_rate_pct
FROM drivers d
JOIN telematics_trips t ON d.driver_id = t.driver_id
LEFT JOIN claims c ON d.driver_id = c.driver_id
GROUP BY age_group
ORDER BY avg_risk_score DESC;


-- ============================================================
-- 3. CLAIM ANALYSIS
-- ============================================================

-- 3.1 Claim characteristics
SELECT
    claim_type,
    claim_severity,
    COUNT(claim_id) AS claim_count,
    ROUND(AVG(claim_amount)::NUMERIC, 0) AS avg_claim_amount,
    ROUND(MIN(claim_amount)::NUMERIC, 0) AS min_claim,
    ROUND(MAX(claim_amount)::NUMERIC, 0) AS max_claim,
    SUM(CASE WHEN injury_claim = 'Yes' THEN 1 ELSE 0 END) AS injury_claims,
    SUM(CASE WHEN at_fault = 'Yes' THEN 1 ELSE 0 END) AS at_fault_claims,
    SUM(CASE WHEN time_of_day = 'Night' THEN 1 ELSE 0 END) AS night_claims
FROM claims
GROUP BY claim_type, claim_severity
ORDER BY avg_claim_amount DESC;


-- 3.2 Night driving → claim correlation
SELECT
    CASE
        WHEN AVG(t.night_driving_pct) < 0.10 THEN 'Low Night Driving (<10%)'
        WHEN AVG(t.night_driving_pct) < 0.30 THEN 'Moderate Night Driving (10-30%)'
        ELSE 'High Night Driving (>30%)'
    END AS night_driving_group,
    COUNT(DISTINCT d.driver_id) AS drivers,
    COUNT(DISTINCT c.claim_id) AS claims,
    ROUND(COUNT(DISTINCT c.claim_id)::NUMERIC / COUNT(DISTINCT d.driver_id) * 100, 1) AS claim_rate_pct,
    ROUND(AVG(c.claim_amount)::NUMERIC, 0) AS avg_claim_amount
FROM drivers d
JOIN telematics_trips t ON d.driver_id = t.driver_id
LEFT JOIN claims c ON d.driver_id = c.driver_id
GROUP BY night_driving_group
ORDER BY claim_rate_pct DESC;


-- 3.3 Harsh braking → claim correlation
WITH braking_stats AS (
    SELECT
        driver_id,
        AVG(harsh_braking_events) AS avg_braking_per_trip,
        SUM(trip_distance_miles) AS total_miles
    FROM telematics_trips
    GROUP BY driver_id
)
SELECT
    CASE
        WHEN bs.avg_braking_per_trip = 0 THEN 'No Harsh Braking'
        WHEN bs.avg_braking_per_trip < 3 THEN 'Low (1–2 per trip)'
        WHEN bs.avg_braking_per_trip < 6 THEN 'Moderate (3–5 per trip)'
        ELSE 'High (6+ per trip)'
    END AS braking_group,
    COUNT(DISTINCT d.driver_id) AS drivers,
    COUNT(DISTINCT c.claim_id) AS claims,
    ROUND(COUNT(DISTINCT c.claim_id)::NUMERIC / COUNT(DISTINCT d.driver_id) * 100, 1) AS claim_rate_pct,
    ROUND(AVG(c.claim_amount)::NUMERIC, 0) AS avg_severity
FROM drivers d
JOIN braking_stats bs ON d.driver_id = bs.driver_id
LEFT JOIN claims c ON d.driver_id = c.driver_id
GROUP BY braking_group
ORDER BY claim_rate_pct DESC;


-- ============================================================
-- 4. FRAUD DETECTION
-- ============================================================

-- 4.1 Odometer vs GPS mileage discrepancy (potential fraud flags)
SELECT
    d.driver_id,
    d.annual_mileage_reported,
    ROUND(SUM(t.odometer_miles)::NUMERIC, 1) AS total_odometer_miles,
    ROUND(SUM(t.gps_miles)::NUMERIC, 1) AS total_gps_miles,
    ROUND(ABS(SUM(t.odometer_miles) - SUM(t.gps_miles))::NUMERIC, 1) AS mileage_discrepancy,
    ROUND(
        ABS(SUM(t.odometer_miles) - SUM(t.gps_miles)) / NULLIF(SUM(t.odometer_miles), 0) * 100,
        2
    ) AS discrepancy_pct,
    CASE WHEN COUNT(c.claim_id) > 0 THEN 'Yes' ELSE 'No' END AS has_active_claim,
    CASE
        WHEN ABS(SUM(t.odometer_miles) - SUM(t.gps_miles)) / NULLIF(SUM(t.odometer_miles), 0) > 0.08 THEN 'FLAG — Review Required'
        WHEN ABS(SUM(t.odometer_miles) - SUM(t.gps_miles)) / NULLIF(SUM(t.odometer_miles), 0) > 0.05 THEN 'WATCH'
        ELSE 'Normal'
    END AS fraud_flag
FROM drivers d
JOIN telematics_trips t ON d.driver_id = t.driver_id
LEFT JOIN claims c ON d.driver_id = c.driver_id
GROUP BY d.driver_id, d.annual_mileage_reported
HAVING ABS(SUM(t.odometer_miles) - SUM(t.gps_miles)) / NULLIF(SUM(t.odometer_miles), 0) > 0.04
ORDER BY discrepancy_pct DESC;


-- 4.2 Impossible speed detection (speeds > 100 mph in urban zones)
SELECT
    t.trip_id,
    t.driver_id,
    t.trip_date,
    t.max_speed_mph,
    t.urban_pct,
    t.trip_risk_score,
    CASE WHEN c.claim_id IS NOT NULL THEN 'Yes' ELSE 'No' END AS claim_on_trip_date
FROM telematics_trips t
LEFT JOIN claims c ON t.driver_id = c.driver_id
    AND t.trip_date = c.claim_date
WHERE t.max_speed_mph > 100 AND t.urban_pct > 0.70
ORDER BY t.max_speed_mph DESC;


-- ============================================================
-- 5. UBI PREMIUM PRICING
-- ============================================================

-- 5.1 Pay-per-mile premium calculation by risk tier
WITH driver_risk AS (
    SELECT
        d.driver_id,
        d.premium_annual AS current_flat_premium,
        ROUND(SUM(t.trip_distance_miles)::NUMERIC, 1) AS total_miles,
        ROUND(AVG(t.trip_risk_score)::NUMERIC, 2) AS avg_risk_score,
        CASE
            WHEN AVG(t.trip_risk_score) <= 2.5 THEN 'Tier 1 — Safe'
            WHEN AVG(t.trip_risk_score) <= 5.0 THEN 'Tier 2 — Moderate'
            WHEN AVG(t.trip_risk_score) <= 7.5 THEN 'Tier 3 — High Risk'
            ELSE 'Tier 4 — Very High Risk'
        END AS risk_tier
    FROM drivers d
    JOIN telematics_trips t ON d.driver_id = t.driver_id
    GROUP BY d.driver_id, d.premium_annual
)
SELECT
    driver_id,
    risk_tier,
    total_miles,
    current_flat_premium,
    -- UBI pricing: base rate per mile × risk multiplier
    ROUND(total_miles * CASE risk_tier
        WHEN 'Tier 1 — Safe' THEN 0.04
        WHEN 'Tier 2 — Moderate' THEN 0.07
        WHEN 'Tier 3 — High Risk' THEN 0.12
        ELSE 0.18
    END, 2) AS ubi_premium_calculated,
    ROUND(total_miles * CASE risk_tier
        WHEN 'Tier 1 — Safe' THEN 0.04
        WHEN 'Tier 2 — Moderate' THEN 0.07
        WHEN 'Tier 3 — High Risk' THEN 0.12
        ELSE 0.18
    END - current_flat_premium, 2) AS premium_delta
FROM driver_risk
ORDER BY premium_delta DESC;


-- ============================================================
-- 6. ADVANCED ANALYTICS — WINDOW FUNCTIONS
-- ============================================================

-- 6.1 Trip-to-trip risk score trend per driver (LAG to compute delta)
-- Identifies drivers whose risk is escalating over time
SELECT
    t.driver_id,
    t.trip_id,
    t.trip_date,
    t.trip_risk_score,
    LAG(t.trip_risk_score)  OVER (PARTITION BY t.driver_id ORDER BY t.trip_date) AS prev_trip_risk_score,
    ROUND(
        (t.trip_risk_score -
         LAG(t.trip_risk_score) OVER (PARTITION BY t.driver_id ORDER BY t.trip_date)
        )::NUMERIC, 2
    )                                                                              AS risk_delta,
    AVG(t.trip_risk_score)  OVER (
        PARTITION BY t.driver_id
        ORDER BY t.trip_date
        ROWS BETWEEN 4 PRECEDING AND CURRENT ROW
    )                                                                              AS rolling_5trip_avg_risk,
    ROW_NUMBER() OVER (PARTITION BY t.driver_id ORDER BY t.trip_date)             AS trip_seq
FROM telematics_trips t
ORDER BY t.driver_id, t.trip_date;


-- 6.2 Cumulative miles and running risk score by driver
-- Useful for pay-per-mile billing cut-off and progressive risk reassessment
WITH cumulative_driver AS (
    SELECT
        t.driver_id,
        t.trip_id,
        t.trip_date,
        t.trip_distance_miles,
        t.trip_risk_score,
        SUM(t.trip_distance_miles) OVER (
            PARTITION BY t.driver_id
            ORDER BY t.trip_date
            ROWS UNBOUNDED PRECEDING
        )                                                              AS cumulative_miles,
        AVG(t.trip_risk_score) OVER (
            PARTITION BY t.driver_id
            ORDER BY t.trip_date
            ROWS UNBOUNDED PRECEDING
        )                                                              AS running_avg_risk,
        NTILE(10) OVER (PARTITION BY t.driver_id ORDER BY t.trip_date) AS trip_decile
    FROM telematics_trips t
)
SELECT
    driver_id,
    trip_id,
    trip_date,
    trip_distance_miles,
    ROUND(cumulative_miles::NUMERIC, 1)    AS cumulative_miles,
    ROUND(running_avg_risk::NUMERIC, 3)    AS running_avg_risk_score,
    trip_decile
FROM cumulative_driver
ORDER BY driver_id, trip_date;


-- 6.3 Driver risk tier ranking and peer comparison
-- RANK within age group and overall; LEAD to show gap to next safer tier
WITH driver_summary AS (
    SELECT
        d.driver_id,
        d.age,
        d.gender,
        d.vehicle_type,
        d.premium_annual,
        ROUND(AVG(t.trip_risk_score)::NUMERIC, 2)     AS avg_risk_score,
        ROUND(SUM(t.trip_distance_miles)::NUMERIC, 1) AS total_miles,
        COUNT(DISTINCT c.claim_id)                     AS claim_count,
        CASE
            WHEN d.age < 25 THEN 'Under 25'
            WHEN d.age BETWEEN 25 AND 34 THEN '25–34'
            WHEN d.age BETWEEN 35 AND 49 THEN '35–49'
            WHEN d.age BETWEEN 50 AND 64 THEN '50–64'
            ELSE '65+'
        END AS age_group
    FROM drivers d
    JOIN telematics_trips t ON d.driver_id = t.driver_id
    LEFT JOIN claims c       ON d.driver_id = c.driver_id
    GROUP BY d.driver_id, d.age, d.gender, d.vehicle_type, d.premium_annual
)
SELECT
    driver_id,
    age_group,
    gender,
    vehicle_type,
    avg_risk_score,
    total_miles,
    claim_count,
    premium_annual,
    RANK()      OVER (ORDER BY avg_risk_score ASC)                              AS overall_safety_rank,
    RANK()      OVER (PARTITION BY age_group ORDER BY avg_risk_score ASC)       AS age_group_safety_rank,
    NTILE(4)    OVER (ORDER BY avg_risk_score ASC)                              AS safety_quartile,
    LEAD(avg_risk_score) OVER (PARTITION BY age_group ORDER BY avg_risk_score)  AS next_riskier_peer_score,
    ROUND(
        avg_risk_score -
        LAG(avg_risk_score) OVER (PARTITION BY age_group ORDER BY avg_risk_score)
        ::NUMERIC, 2
    )                                                                           AS gap_from_safer_peer
FROM driver_summary
ORDER BY avg_risk_score ASC;


-- 6.4 Monthly fraud signal trend — rolling odometer discrepancy
-- Detects whether a driver's odometer manipulation is increasing over time
WITH monthly_mileage AS (
    SELECT
        driver_id,
        DATE_TRUNC('month', trip_date)      AS trip_month,
        SUM(odometer_miles)                 AS monthly_odometer,
        SUM(gps_miles)                      AS monthly_gps,
        ABS(SUM(odometer_miles) - SUM(gps_miles))
            / NULLIF(SUM(odometer_miles), 0) AS monthly_discrepancy_rate
    FROM telematics_trips
    GROUP BY driver_id, DATE_TRUNC('month', trip_date)
)
SELECT
    driver_id,
    trip_month,
    ROUND(monthly_odometer::NUMERIC, 1)                        AS monthly_odometer_miles,
    ROUND(monthly_gps::NUMERIC, 1)                             AS monthly_gps_miles,
    ROUND(monthly_discrepancy_rate * 100::NUMERIC, 2)          AS discrepancy_pct,
    LAG(monthly_discrepancy_rate) OVER (
        PARTITION BY driver_id ORDER BY trip_month
    )                                                          AS prev_month_discrepancy_rate,
    ROUND(
        AVG(monthly_discrepancy_rate) OVER (
            PARTITION BY driver_id
            ORDER BY trip_month
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ) * 100 ::NUMERIC, 2
    )                                                          AS rolling_3m_avg_discrepancy_pct,
    CASE
        WHEN monthly_discrepancy_rate > 0.08
             AND monthly_discrepancy_rate > LAG(monthly_discrepancy_rate) OVER (
                 PARTITION BY driver_id ORDER BY trip_month
             ) THEN 'ESCALATING FLAG'
        WHEN monthly_discrepancy_rate > 0.08 THEN 'FLAG'
        WHEN monthly_discrepancy_rate > 0.05 THEN 'WATCH'
        ELSE 'Normal'
    END AS fraud_trend_signal
FROM monthly_mileage
ORDER BY driver_id, trip_month;


-- 6.5 Premium savings leaderboard — safest drivers and their UBI vs flat savings
-- Uses RANK to identify drivers who benefit most / least from UBI transition
WITH ubi_comparison AS (
    SELECT
        d.driver_id,
        d.age,
        d.gender,
        d.state,
        d.premium_annual AS flat_premium,
        ROUND(SUM(t.trip_distance_miles)::NUMERIC, 1) AS total_miles,
        ROUND(AVG(t.trip_risk_score)::NUMERIC, 2)     AS avg_risk_score,
        ROUND(SUM(t.trip_distance_miles) * CASE
            WHEN AVG(t.trip_risk_score) <= 2.5 THEN 0.04
            WHEN AVG(t.trip_risk_score) <= 5.0 THEN 0.07
            WHEN AVG(t.trip_risk_score) <= 7.5 THEN 0.12
            ELSE 0.18
        END ::NUMERIC, 2)                             AS ubi_premium
    FROM drivers d
    JOIN telematics_trips t ON d.driver_id = t.driver_id
    GROUP BY d.driver_id, d.age, d.gender, d.state, d.premium_annual
)
SELECT
    driver_id,
    age,
    gender,
    state,
    flat_premium,
    ubi_premium,
    ROUND((flat_premium - ubi_premium)::NUMERIC, 2)          AS savings_from_ubi,
    ROUND((flat_premium - ubi_premium) / flat_premium * 100
          ::NUMERIC, 1)                                       AS savings_pct,
    total_miles,
    avg_risk_score,
    RANK() OVER (ORDER BY (flat_premium - ubi_premium) DESC) AS savings_rank,
    RANK() OVER (ORDER BY (flat_premium - ubi_premium) ASC)  AS most_penalised_rank,
    SUM(flat_premium - ubi_premium) OVER ()                  AS total_portfolio_savings
FROM ubi_comparison
ORDER BY savings_from_ubi DESC;
