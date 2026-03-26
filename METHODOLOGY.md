# Methodology — Telematics & Usage-Based Insurance Analytics

This document records analytical decisions, alternatives considered, and known limitations for the telematics UBI project.

---

## 1. Data Decisions

### Why synthetic data?
Real telematics data is proprietary to insurers and device manufacturers. This project uses simulated data calibrated against:
- Published UBI programme statistics (LexisNexis Risk Solutions, 2023)
- Academic literature on driving behaviour and claim frequency
- Publicly available progressive Snapshot programme statistics

**Realism checks:**
- Claim rate (40%) is higher than typical UBI portfolio (~20%) — reflects a high-risk cohort
- Harsh braking event distributions calibrated to published IoT sensor studies
- Odometer/GPS discrepancy rates reflect real-world vehicle odometer drift (~2–3%) plus outlier fraud cases

### Trip vs driver level
Raw data is **trip-level** (266 trips across 100 drivers). Most analyses require aggregation to driver level. All aggregations are computed within the notebook — no pre-aggregated features are stored in CSVs, ensuring the aggregation logic is transparent and auditable.

---

## 2. Risk Segmentation (Clustering)

### Algorithm: K-Means
K-Means was chosen for risk segmentation because:
- Produces hard cluster assignments (each driver belongs to exactly one tier) — needed for clean premium pricing
- Fast and interpretable — actuaries and underwriters can understand centroid-based tiers
- PCA visualisation of clusters is straightforward

**Alternatives considered:**
| Method | Why not chosen |
|---|---|
| DBSCAN | Produces noise points (-1); hard to translate to pricing tiers |
| Hierarchical clustering | Doesn't scale; dendrogram hard to explain to non-technical stakeholders |
| Gaussian Mixture Models | Soft assignments; premium pricing requires hard boundaries |

### k=4 selection
k was selected using both the **elbow method** (inertia vs k) and **silhouette score**. k=4 gives silhouette ≈ 0.41, which is reasonable for telematics data with natural overlap between moderate and high-risk drivers. k=4 also maps cleanly to a 4-tier pricing grid (Safe / Moderate / High / Very High), which is standard in UBI programmes.

### Feature scaling
All clustering features are **StandardScaler-normalised** before K-Means. Without scaling, total_miles (thousands) would dominate the distance metric over night_driving_pct (0–1 range).

### Cluster label stability
Cluster labels (1=Safe → 4=Very High) are assigned by sorting clusters by their mean risk score post-hoc. This ensures tier labels are consistent across runs and interpretable, since K-Means labels are arbitrary.

---

## 3. Claim Prediction Model

### Algorithm: Gradient Boosting
GBT was chosen as the primary model because:
- Captures non-linear interactions between telematics features (night driving × speed × braking)
- Naturally handles the mix of continuous and count features without preprocessing
- SHAP values provide per-prediction explainability — required for insurance regulatory filings in some jurisdictions

**Alternatives evaluated:**
| Model | AUC | Notes |
|---|---|---|
| Logistic Regression (traditional) | ~0.71 | Good baseline; underperforms on non-linear interactions |
| Logistic Regression (full features) | ~0.75 | Better; confirms telematics signal is additive to traditional features |
| Gradient Boosting (full features) | ~0.84 | Best overall |
| Neural Network | Not evaluated | Black-box; regulatory concerns; sample size too small |

### Feature engineering
Trip-level features are aggregated to driver-level using:
- **Mean** for rate variables (avg_risk_score, night_driving_pct)
- **Sum** for count/cumulative variables (total_miles, total_harsh_braking)
- **Max** for extreme-event variables (max_speed)

**Alternative:** Per-trip sequence modelling (LSTM on trip time series). Would require much more data (10+ trips per driver minimum) and is overkill for this dataset.

### Class imbalance
Claim rate is 40% — relatively balanced. No SMOTE required. `stratify=y` used in train/test split to preserve class ratio.

---

## 4. Fraud Detection

### Odometer/GPS discrepancy threshold
- **>8% discrepancy → FLAG**: Based on published IoT studies showing genuine vehicle odometer drift is <3%; >8% strongly suggests tampering
- **>5% → WATCH**: Borderline range that may reflect GPS signal gaps in tunnels/garages

**Alternative:** Statistical threshold (mean ± 2σ of discrepancy distribution). Not used — absolute thresholds are more defensible in a fraud investigation context; statistical thresholds shift with the overall population.

### Isolation Forest parameters
- `contamination=0.09` (9% expected anomaly rate)
- Default `n_estimators=100`
- Features: odometer discrepancy, max speed, avg risk score, trip count

The contamination parameter sets the threshold for the anomaly score. 9% was chosen to flag the top decile of unusual drivers while avoiding excessive false positives.

**Limitation:** Isolation Forest is unsupervised — it detects statistical outliers, not confirmed fraud. All flags require human review before action.

### Composite fraud score weights
| Signal | Weight | Rationale |
|---|---|---|
| Anomaly detection (IF) | 40% | Multivariate, catches what rules miss |
| Odometer discrepancy | 35% | Most directly actionable signal |
| Impossible speed events | 15% | Strong indicator but rare |
| Active claim flag | 10% | Elevates priority when fraud and claim co-occur |

**Alternative:** Logistic regression trained on labelled fraud cases. Not available — no ground-truth fraud labels in this dataset. Composite score is a reasonable proxy.

---

## 5. UBI Premium Pricing

### Rate per mile calibration
Base rates ($0.04–$0.18/mile) are approximations calibrated to:
- Progressive Snapshot published discount/surcharge ranges
- Cambridge Mobile Telematics published UBI rate studies
- Breakeven analysis: UBI premium should average to flat premium × (1 + target loss ratio adjustment)

**Limitation:** Real actuarial rate-making requires filed rates, loss development triangles, and regulatory approval. These rates are illustrative.

### Premium savings calculator
The calculator assumes drivers' annual mileage is approximated from observed trip data. In practice, UBI mileage is measured on a per-policy-period basis; observed trips in this dataset represent a sample.

---

## 6. Behavioural Drift Analysis

### Drift definition
A driver is classified as "Deteriorating" if the linear slope of their weekly risk score > +0.05 per week (i.e., risk score increases by 0.05 points per week on average).

**Limitation:** 3-point minimum (3 weeks of data) is a very short trend window. In production, use ≥8 weeks before flagging deterioration to reduce false positives.

### Intervention triggers
In a production system, deteriorating drivers would trigger an automated alert:
- SMS nudge after 2 consecutive high-risk trips
- Premium adjustment warning after 4-week deterioration
- Human outreach after 8-week sustained deterioration

---

## 7. Known Limitations

| Limitation | Impact | Mitigation |
|---|---|---|
| Synthetic data | Not generalisable to real portfolios | Calibrated to published statistics |
| Trip sample (266 trips, 100 drivers) | Highly variable per-driver estimates | Aggregate; note in exec summaries |
| No time ordering in raw trips | Drift analysis relies on trip_date — verify in production | Documented |
| Contamination parameter (IF) is subjective | Changes number of flags | Sensitivity analysis available |
| No ground-truth fraud labels | Unsupervised anomaly detection only | Human review required for all flags |
| Short behavioural drift window | High false positive rate | Require ≥4 weeks before action |
| Simplified UBI rate cards | Not filed/actuarially validated | Illustrative purposes only |

---

## 8. What I Would Do Differently in Production

1. **Per-trip sequence model** — LSTM on ordered trip data for richer behavioural signals
2. **Real-time scoring API** — expose model as REST endpoint; score each new trip as it arrives
3. **Labelled fraud data** — train supervised classifier once ground-truth fraud labels accumulate
4. **Actuarial rate filing** — replace illustrative rates with filed rates per state
5. **Telematics data quality monitoring** — track GPS signal loss rate, sensor dropout frequency
6. **A/B test behaviour coaching** — randomise coaching interventions to measure causal claim reduction
7. **Multi-policy churn model** — UBI programme economics depend on retaining good risks and pricing out bad ones; add churn prediction
