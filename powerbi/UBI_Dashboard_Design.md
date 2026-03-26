# UBI Telematics Executive Dashboard — Power BI Design Specification

## Overview

Four-page Power BI dashboard for the UBI product team. Audience: underwriting leadership, actuarial team, fraud investigators, and product managers.

---

## Data Model

| Table | Source | Grain |
|---|---|---|
| `Drivers` | drivers.csv | 1 row per driver |
| `Trips` | telematics_trips.csv | 1 row per trip |
| `Claims` | claims.csv | 1 row per claim |

### Relationships
- `Trips[driver_id]` → `Drivers[driver_id]` (Many-to-One)
- `Claims[driver_id]` → `Drivers[driver_id]` (Many-to-One)

---

## Page 1: Fleet Overview & Risk Distribution

### KPI Cards
1. **Total Drivers** — COUNT(driver_id)
2. **Avg Trip Risk Score** — AVG(trip_risk_score)
3. **30-Day Claim Rate** — claims / drivers × 100
4. **Total Claim Exposure** — SUM(claim_amount)

### DAX Measures

```dax
Avg Risk Score =
AVERAGEX(Trips, Trips[trip_risk_score])

Claim Rate % =
DIVIDE(COUNTROWS(Claims), COUNTROWS(Drivers)) * 100

Risk Tier =
SWITCH(TRUE(),
    [Avg Risk Score] <= 2.5, "Tier 1 — Safe",
    [Avg Risk Score] <= 5.0, "Tier 2 — Moderate",
    [Avg Risk Score] <= 7.5, "Tier 3 — High Risk",
    "Tier 4 — Very High Risk"
)

UBI Premium per Mile =
SWITCH([Risk Tier],
    "Tier 1 — Safe", 0.04,
    "Tier 2 — Moderate", 0.07,
    "Tier 3 — High Risk", 0.12,
    0.18
)
```

### Visuals
- **Donut chart**: Driver distribution by risk tier (colour: green=Safe, yellow=Moderate, orange=High, red=Very High)
- **Bar chart**: Claim rate by risk tier — shows dose-response
- **Scatter**: Avg max speed (x) vs avg harsh braking (y), colour = risk tier, size = total miles
- **Histogram**: Trip risk score distribution across fleet
- **Map**: Driver density by US state, colour by avg risk score

---

## Page 2: Driving Behaviour Deep Dive

### KPI Cards
1. Avg Harsh Braking Events per Trip
2. % Trips with Night Driving > 50%
3. Avg Phone Use Events per Trip
4. % Drivers Speeding (max > 90 mph)

### Visuals
- **Heatmap**: Hour of day × Day of week → avg trip risk score (shows when risky driving occurs)
- **Bar chart**: Harsh braking events by vehicle type
- **Box plot**: Trip risk score by age group (young drivers vs mature)
- **Line chart**: Trip risk score trend over months (for fleet behaviour change monitoring)
- **Table**: Top 20 highest-risk drivers with drill-through to individual trip history

### Slicers
- Age group
- State
- Vehicle type
- Gender
- Date range (trip_date)

---

## Page 3: Claims Analysis & Loss Trends

### KPI Cards
1. Total Claims
2. Total Claim Cost
3. Avg Claim Severity
4. At-Fault Claim Rate

### Visuals
- **Waterfall**: Total claims by severity tier (Minor / Moderate / Severe)
- **Stacked bar**: Claims by time of day (Day / Evening / Night) — split by at-fault vs not at-fault
- **Scatter**: Driver avg risk score (x) vs claim amount (y) — shows risk-loss correlation
- **Funnel**: Claim triage pipeline (Reported → Adjudicated → Paid → Closed)
- **Map**: Claim hotspots by state (bubble size = total claim cost)

---

## Page 4: Fraud Detection & Odometer Monitoring

### KPI Cards
1. Flagged Policies (odometer discrepancy > 8%)
2. Avg GPS vs Odometer Deviation
3. Potential Fraud Exposure ($)
4. Impossible Speed Events (>100 mph urban)

### DAX Measures

```dax
Odometer Deviation % =
DIVIDE(
    ABS(SUM(Trips[odometer_miles]) - SUM(Trips[gps_miles])),
    SUM(Trips[odometer_miles])
) * 100

Fraud Flag =
IF([Odometer Deviation %] > 8, "FLAG", IF([Odometer Deviation %] > 5, "WATCH", "OK"))

Potential Fraud Exposure =
CALCULATE(SUM(Claims[claim_amount]),
    FILTER(Claims, [Odometer Deviation %] > 8))
```

### Visuals
- **Ranked table**: Drivers sorted by odometer deviation % — flagged rows highlighted red
- **Scatter**: GPS miles (x) vs odometer miles (y) — dots above/below 45° line = discrepancy
- **Bar chart**: High-speed urban events by driver
- **Alert banner**: "X policies require SIU referral" — dynamic based on slicer

### Drill-Through
- Click any flagged driver → see all their trips, odometer vs GPS per trip, active claims, contact info

---

## Formatting

| Element | Spec |
|---|---|
| Background | #F9FAFB |
| Primary | #1E3A5F |
| Safe | #059669 |
| Moderate | #F59E0B |
| High | #EF4444 |
| Very High | #7F1D1D |
| Font | Segoe UI |

- Refresh: nightly at 03:00
- Publish to: Power BI Service / Insurance Analytics workspace
- Row-level security: underwriters see only their assigned territory
