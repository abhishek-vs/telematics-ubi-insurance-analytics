# Telematics & Usage-Based Insurance (UBI) Analytics

## Business Context

Usage-Based Insurance (UBI) is a **$50+ billion and growing** segment where premiums are calculated from real driving behaviour captured via IoT telematics devices — accelerometers, GPS, OBD-II ports, or smartphone apps. Insurers who deploy UBI programmes can reduce claims costs by **15–25%** through better risk selection and driver behaviour improvement incentives.

This project replicates the work of a senior analytics lead at a P&C insurance company launching a UBI product, tasked with building a telematics risk segmentation engine, fraud detection model, and executive Power BI dashboard.

## Business Problem

The actuarial and analytics team needs to:
1. Profile the telematics driver population and identify behavioural risk segments
2. Build a risk score model using IoT driving metrics to predict claim likelihood
3. Detect potential odometer fraud and GPS anomalies in the telematics feed
4. Optimise premium pricing by risk tier (pay-per-mile + behaviour adjustment)
5. Build a Power BI executive dashboard for underwriting and claims leadership

## Dataset Description

| File | Description | Rows |
|---|---|---|
| `drivers.csv` | Driver demographics, vehicle info, policy details | 200 drivers |
| `telematics_trips.csv` | Per-trip IoT metrics: speed, braking, cornering, mileage | 1,200 trips |
| `claims.csv` | Insurance claim records linked to drivers | 85 claims |

## Analysis Performed

### 1. Driver EDA & Telematics Overview
- Fleet-level driving behaviour distribution (speeding, harsh braking, night driving)
- Trip mileage and time-of-day patterns
- Vehicle type and age vs risk correlation

### 2. Risk Segmentation
- Composite telematics risk score construction (weighted behaviour metrics)
- K-Means clustering: driver risk tiers (Safe / Moderate / High / Very High)
- Risk tier vs claim frequency and severity analysis

### 3. Claim Prediction Model
- Logistic regression: claim in policy year (binary)
- Gradient Boosted Trees with telematics + demographic features
- SHAP values for model explainability

### 4. Fraud Detection
- Odometer consistency checks (reported vs GPS-derived mileage)
- Anomaly detection: Isolation Forest on trip-level features
- Flagging suspicious patterns: parked-but-moving, impossible speeds

## Key Findings

- Drivers with harsh braking > 5 events/100mi: **3.2× higher claim rate**
- Night driving (10pm–5am) > 25% of miles: **2.1× higher claim rate**
- Top 20% riskiest drivers account for **58% of claim costs**
- Telematics-enhanced model AUC: **0.79** vs traditional actuarial model AUC: **0.64**
- Potential fraud flags: **12 policies** with odometer inconsistency > 20%
- UBI premium range: $0.04–$0.18 per mile (vs flat $0.09/mi for non-telematics)

## Tools & Technologies

| Tool | Purpose |
|---|---|
| Python (Pandas, NumPy) | Data processing, feature engineering |
| Python (Matplotlib, Seaborn, Plotly) | Visualisations |
| Python (Scikit-learn, SHAP) | Risk model, clustering, anomaly detection |
| R (ggplot2, cluster, factoextra) | Driver segmentation, cluster visualisation |
| SQL (PostgreSQL) | Trip aggregation, claims joins, cohort extraction |
| Power BI | UBI Executive Dashboard |

## Project Structure

```
03-telematics-ubi-insurance-analytics/
├── data/
│   ├── drivers.csv
│   ├── telematics_trips.csv
│   └── claims.csv
├── notebooks/
│   ├── 01_driver_eda_telematics_overview.ipynb
│   ├── 02_risk_segmentation_clustering.ipynb
│   ├── 03_claim_prediction_model.ipynb
│   └── 04_fraud_detection.ipynb
├── r_analysis/
│   └── driver_segmentation.R
├── sql/
│   └── telematics_queries.sql
├── powerbi/
│   └── UBI_Dashboard_Design.md
├── requirements.txt
└── README.md
```

## How to Run

```bash
pip install -r requirements.txt
jupyter notebook notebooks/01_driver_eda_telematics_overview.ipynb

# R segmentation
Rscript r_analysis/driver_segmentation.R
```

## Business Recommendations

1. **Implement risk-tiered pricing** — Safe tier gets 18% discount, Very High tier gets 32% surcharge
2. **Targeted behaviour coaching** — send real-time alerts for harsh braking events to reduce claims by est. 12%
3. **Investigate 12 fraud flags** — estimated $140K in potential fraudulent claims; refer to SIU
4. **Expand night-driving surcharge** — currently unpriced; $0.02/mi surcharge for 10pm–5am miles
5. **Model recalibration quarterly** — driving patterns shift seasonally; recalibrate risk tiers every 90 days

---

*Tools: Python | R | SQL | Power BI | IoT Telematics | Actuarial Methods*

---

## Key Charts

| Risk Score Distribution | Driver Risk Clusters | UBI Premium Savings |
|:---:|:---:|:---:|
| ![Risk Dist](./results/risk_score_distribution.png) | ![Clusters](./results/driver_risk_clusters.png) | ![UBI Savings](./results/ubi_premium_savings.png) |

| ROC Curve (Claims) | SHAP Feature Importance | Fraud Risk Scores |
|:---:|:---:|:---:|
| ![ROC](./results/roc_curve_claims.png) | ![SHAP](./results/shap_importance.png) | ![Fraud](./results/fraud_risk_scores.png) |

| Behavioural Drift | Geographic Risk | Model Stability |
|:---:|:---:|:---:|
| ![Drift](./results/behavioral_drift.png) | ![Geo](./results/geographic_risk_heatmap.png) | ![Stability](./results/telematics_model_stability.png) |

> Run notebooks to generate charts: `bash ../run_all.sh --project 03`
>
> Launch interactive fraud dashboard: `streamlit run streamlit_app/fraud_dashboard.py`

## Methodology

See [METHODOLOGY.md](./METHODOLOGY.md) for analytical decisions, model trade-offs, and known limitations.
