"""
Telematics Fraud Detection Dashboard
Interactive Streamlit app for investigating driver fraud signals.

Run: streamlit run fraud_dashboard.py
     (from the streamlit_app/ directory)
"""

import streamlit as st
import pandas as pd
import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.colors as mcolors
from sklearn.ensemble import IsolationForest
from sklearn.preprocessing import StandardScaler
import warnings
warnings.filterwarnings('ignore')

# ── Page config ───────────────────────────────────────────────
st.set_page_config(
    page_title="UBI Fraud Detection Dashboard",
    page_icon="🔍",
    layout="wide",
    initial_sidebar_state="expanded",
)

# ── Load data ─────────────────────────────────────────────────
@st.cache_data
def load_data():
    data_dir = "../data"
    drivers = pd.read_csv(f"{data_dir}/drivers.csv")
    trips   = pd.read_csv(f"{data_dir}/telematics_trips.csv")
    claims  = pd.read_csv(f"{data_dir}/claims.csv")
    return drivers, trips, claims

@st.cache_data
def build_driver_features(contamination: float):
    drivers, trips, claims = load_data()

    driver_feats = trips.groupby('driver_id').agg(
        odometer_miles=('odometer_miles', 'sum'),
        gps_miles=('gps_miles', 'sum'),
        max_speed=('max_speed_mph', 'max'),
        avg_risk=('trip_risk_score', 'mean'),
        n_trips=('trip_id', 'count'),
        total_miles=('trip_distance_miles', 'sum'),
        night_pct=('night_driving_pct', 'mean'),
        phone_events=('phone_use_events', 'sum'),
        harsh_brake=('harsh_braking_events', 'mean'),
    ).reset_index()

    driver_feats['odo_gps_pct'] = (
        abs(driver_feats['odometer_miles'] - driver_feats['gps_miles'])
        / driver_feats['odometer_miles'].replace(0, np.nan)
    ).fillna(0)

    speed_events = (
        trips[trips['max_speed_mph'] > 100]
        .groupby('driver_id').size().reset_index(name='impossible_speed_events')
    )
    driver_feats = driver_feats.merge(speed_events, on='driver_id', how='left')
    driver_feats['impossible_speed_events'] = driver_feats['impossible_speed_events'].fillna(0)

    claim_summary = claims.groupby('driver_id').agg(
        claim_count=('claim_id', 'count'),
        total_claim_amount=('claim_amount', 'sum'),
    ).reset_index()
    driver_feats = driver_feats.merge(claim_summary, on='driver_id', how='left')
    driver_feats['claim_count'] = driver_feats['claim_count'].fillna(0)
    driver_feats['total_claim_amount'] = driver_feats['total_claim_amount'].fillna(0)

    driver_feats = driver_feats.merge(
        drivers[['driver_id', 'age', 'gender', 'state', 'vehicle_type',
                 'annual_mileage_reported', 'premium_annual']],
        on='driver_id', how='left'
    )

    feat_cols = ['odo_gps_pct', 'max_speed', 'avg_risk', 'n_trips']
    X_sc = StandardScaler().fit_transform(driver_feats[feat_cols])
    iso = IsolationForest(contamination=contamination, random_state=42)
    driver_feats['anomaly_flag'] = (iso.fit_predict(X_sc) == -1).astype(int)
    driver_feats['anomaly_score'] = -iso.score_samples(X_sc)

    return driver_feats

def compute_fraud_score(df, w_odo, w_anomaly, w_speed, w_claim):
    return (
        df['odo_gps_pct'].clip(0, 0.2) / 0.2 * w_odo +
        df['anomaly_flag'] * w_anomaly +
        (df['impossible_speed_events'] > 0).astype(int) * w_speed +
        (df['claim_count'] > 0).astype(int) * w_claim
    )

# ── Sidebar controls ──────────────────────────────────────────
st.sidebar.title("Controls")
st.sidebar.markdown("---")

st.sidebar.subheader("Isolation Forest")
contamination = st.sidebar.slider(
    "Contamination rate (% anomalies expected)",
    min_value=0.05, max_value=0.20, value=0.09, step=0.01,
    help="Higher = more drivers flagged as anomalous"
)

st.sidebar.subheader("Fraud Score Weights")
w_odo     = st.sidebar.slider("Odometer discrepancy weight", 0, 50, 35)
w_anomaly = st.sidebar.slider("Isolation Forest anomaly weight", 0, 50, 40)
w_speed   = st.sidebar.slider("Impossible speed events weight", 0, 30, 15)
w_claim   = st.sidebar.slider("Active claim weight", 0, 20, 10)

st.sidebar.markdown("---")
st.sidebar.subheader("Investigation Thresholds")
urgent_threshold = st.sidebar.slider("URGENT threshold (score ≥)", 50, 90, 75)
high_threshold   = st.sidebar.slider("HIGH threshold (score ≥)", 20, 70, 50)

# ── Load & score ──────────────────────────────────────────────
df = build_driver_features(contamination)
df['fraud_score'] = compute_fraud_score(df, w_odo, w_anomaly, w_speed, w_claim)
df['priority'] = df['fraud_score'].apply(
    lambda x: 'URGENT' if x >= urgent_threshold else 'HIGH' if x >= high_threshold else 'Normal'
)

high_risk = df[df['priority'].isin(['URGENT', 'HIGH'])].sort_values('fraud_score', ascending=False)

# ── Main layout ───────────────────────────────────────────────
st.title("🔍 UBI Telematics — Fraud Detection Dashboard")
st.markdown("Composite fraud risk scoring using odometer discrepancy, Isolation Forest anomaly detection, "
            "impossible speed events, and active claim co-occurrence.")

# ── KPI strip ─────────────────────────────────────────────────
c1, c2, c3, c4, c5 = st.columns(5)
c1.metric("Total Drivers", len(df))
c2.metric("URGENT Cases", (df['priority'] == 'URGENT').sum(),
          delta=None, delta_color="off")
c3.metric("HIGH Cases",   (df['priority'] == 'HIGH').sum())
c4.metric("Anomalies (IF)", df['anomaly_flag'].sum())
c5.metric("Claim Exposure at Risk",
          f"${high_risk['total_claim_amount'].sum():,.0f}")

st.markdown("---")

# ── Two-column layout ─────────────────────────────────────────
col_left, col_right = st.columns([2, 1])

with col_left:
    st.subheader("Fraud Risk Score — All Drivers")
    fig, ax = plt.subplots(figsize=(10, 4))
    colors = ['#d32f2f' if p == 'URGENT' else '#f57c00' if p == 'HIGH' else '#9e9e9e'
              for p in df.sort_values('driver_id')['priority']]
    ax.bar(df.sort_values('driver_id')['driver_id'].astype(str),
           df.sort_values('driver_id')['fraud_score'],
           color=colors, width=0.8)
    ax.axhline(urgent_threshold, color='#d32f2f', linestyle='--', lw=1.5,
               label=f'URGENT ≥ {urgent_threshold}')
    ax.axhline(high_threshold, color='#f57c00', linestyle=':', lw=1.5,
               label=f'HIGH ≥ {high_threshold}')
    ax.set_xlabel('Driver ID')
    ax.set_ylabel('Composite Fraud Score')
    ax.set_title('Fraud Risk Score by Driver')
    ax.set_xticks([])
    ax.legend(fontsize=9)
    plt.tight_layout()
    st.pyplot(fig)
    plt.close()

with col_right:
    st.subheader("Signal Breakdown")
    signal_counts = {
        'Odo. Discrepancy >5%': (df['odo_gps_pct'] > 0.05).sum(),
        'Impossible Speed': (df['impossible_speed_events'] > 0).sum(),
        'IF Anomaly': df['anomaly_flag'].sum(),
        'Active Claim': (df['claim_count'] > 0).sum(),
    }
    fig2, ax2 = plt.subplots(figsize=(5, 4))
    ax2.barh(list(signal_counts.keys()), list(signal_counts.values()),
             color=['#1976d2', '#f57c00', '#d32f2f', '#616161'])
    ax2.set_xlabel('Drivers with Signal')
    ax2.set_title('Fraud Signals (all drivers)')
    plt.tight_layout()
    st.pyplot(fig2)
    plt.close()

st.markdown("---")

# ── Investigation case table ──────────────────────────────────
st.subheader(f"Investigation Queue — {len(high_risk)} Cases")

if not high_risk.empty:
    display_cols = ['driver_id', 'age', 'gender', 'state', 'vehicle_type',
                    'fraud_score', 'priority',
                    'odo_gps_pct', 'impossible_speed_events', 'anomaly_flag',
                    'claim_count', 'total_claim_amount', 'avg_risk']
    display_cols = [c for c in display_cols if c in high_risk.columns]
    styled = high_risk[display_cols].copy()
    styled['odo_gps_pct'] = (styled['odo_gps_pct'] * 100).round(1).astype(str) + '%'
    styled['total_claim_amount'] = styled['total_claim_amount'].apply(lambda x: f"${x:,.0f}")
    styled['fraud_score'] = styled['fraud_score'].round(1)
    styled['avg_risk'] = styled['avg_risk'].round(2)

    def highlight_priority(row):
        if row['priority'] == 'URGENT':
            return ['background-color: #ffcdd2'] * len(row)
        elif row['priority'] == 'HIGH':
            return ['background-color: #ffe0b2'] * len(row)
        return [''] * len(row)

    st.dataframe(
        styled.style.apply(highlight_priority, axis=1),
        use_container_width=True,
        height=min(400, 50 + len(high_risk) * 35),
    )
else:
    st.info("No drivers meet the current thresholds. Try lowering the HIGH threshold.")

st.markdown("---")

# ── Driver deep-dive ──────────────────────────────────────────
st.subheader("Driver Deep-Dive")
driver_ids = sorted(high_risk['driver_id'].tolist()) if not high_risk.empty else sorted(df['driver_id'].tolist())
selected_driver = st.selectbox("Select a driver to investigate:", driver_ids)

if selected_driver:
    row = df[df['driver_id'] == selected_driver].iloc[0]
    dc1, dc2, dc3, dc4 = st.columns(4)
    dc1.metric("Fraud Score", f"{row['fraud_score']:.1f}")
    dc2.metric("Priority", row['priority'])
    dc3.metric("Odo/GPS Discrepancy", f"{row['odo_gps_pct']*100:.1f}%")
    dc4.metric("Anomaly Score (IF)", f"{row['anomaly_score']:.3f}")

    dd1, dd2 = st.columns(2)
    with dd1:
        st.markdown("**Driver Profile**")
        profile = {
            "Age": row.get('age', 'N/A'),
            "Gender": row.get('gender', 'N/A'),
            "State": row.get('state', 'N/A'),
            "Vehicle Type": row.get('vehicle_type', 'N/A'),
            "Annual Mileage (Reported)": f"{row.get('annual_mileage_reported', 0):,.0f} mi",
            "Annual Premium": f"${row.get('premium_annual', 0):,.0f}",
        }
        for k, v in profile.items():
            st.write(f"**{k}:** {v}")
    with dd2:
        st.markdown("**Fraud Signals**")
        signals = {
            "Total Trips Observed": int(row['n_trips']),
            "Odometer Miles": f"{row['odometer_miles']:,.0f}",
            "GPS Miles": f"{row['gps_miles']:,.0f}",
            "Impossible Speed Events": int(row['impossible_speed_events']),
            "Claims Filed": int(row['claim_count']),
            "Total Claim Amount": f"${row['total_claim_amount']:,.0f}",
            "Avg Trip Risk Score": f"{row['avg_risk']:.2f}",
            "Night Driving %": f"{row['night_pct']*100:.1f}%",
        }
        for k, v in signals.items():
            st.write(f"**{k}:** {v}")

st.markdown("---")
st.caption("DA Portfolio · Telematics & UBI Insurance Analytics · Built with Streamlit")
