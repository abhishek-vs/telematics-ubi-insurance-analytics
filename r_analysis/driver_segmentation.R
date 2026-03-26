# ============================================================
# Telematics & UBI Insurance Analytics
# R Script: Driver Segmentation via K-Means Clustering
# ============================================================

# install.packages(c("tidyverse", "cluster", "factoextra", "ggplot2", "corrplot"))

library(tidyverse)
library(cluster)
library(factoextra)
library(ggplot2)
library(corrplot)

cat("=== UBI Driver Segmentation Analysis ===\n\n")

# ============================================================
# 1. LOAD & AGGREGATE DATA
# ============================================================
drivers <- read_csv("../data/drivers.csv")
trips   <- read_csv("../data/telematics_trips.csv")
claims  <- read_csv("../data/claims.csv")

# Aggregate trips to driver level
driver_trips <- trips %>%
  group_by(driver_id) %>%
  summarise(
    n_trips              = n(),
    total_miles          = sum(trip_distance_miles),
    avg_max_speed        = mean(max_speed_mph),
    avg_speed            = mean(avg_speed_mph),
    total_harsh_braking  = sum(harsh_braking_events),
    total_harsh_accel    = sum(harsh_acceleration_events),
    total_cornering      = sum(sharp_cornering_events),
    avg_night_pct        = mean(night_driving_pct),
    total_phone_events   = sum(phone_use_events),
    avg_trip_risk        = mean(trip_risk_score),
    harsh_braking_rate   = sum(harsh_braking_events) / sum(trip_distance_miles) * 100,
    odometer_gps_dev_pct = abs(sum(odometer_miles) - sum(gps_miles)) / sum(odometer_miles)
  )

# Merge with driver demographics
has_claim <- claims %>%
  group_by(driver_id) %>%
  summarise(
    claim_count    = n(),
    total_loss     = sum(claim_amount),
    had_claim      = 1L
  )

df <- drivers %>%
  left_join(driver_trips, by = "driver_id") %>%
  left_join(has_claim, by = "driver_id") %>%
  mutate(
    had_claim   = replace_na(had_claim, 0L),
    claim_count = replace_na(claim_count, 0L),
    total_loss  = replace_na(total_loss, 0)
  )

cat(sprintf("Drivers: %d | With claims: %d (%.1f%%)\n\n",
    nrow(df), sum(df$had_claim), 100 * mean(df$had_claim)))


# ============================================================
# 2. FEATURE SELECTION & STANDARDISATION
# ============================================================
cluster_features <- c(
  "avg_max_speed", "avg_night_pct", "harsh_braking_rate",
  "total_phone_events", "avg_trip_risk", "odometer_gps_dev_pct"
)

cluster_data <- df %>%
  select(all_of(cluster_features)) %>%
  mutate(across(everything(), ~replace_na(., 0))) %>%
  scale()

cat("Feature correlation matrix:\n")
corr_mat <- cor(df %>% select(all_of(cluster_features)) %>% mutate(across(everything(), ~replace_na(., 0))))
print(round(corr_mat, 3))


# ============================================================
# 3. OPTIMAL NUMBER OF CLUSTERS (ELBOW METHOD)
# ============================================================
set.seed(42)
wss <- map_dbl(1:8, function(k) {
  kmeans(cluster_data, centers = k, nstart = 25)$tot.withinss
})

elbow_df <- tibble(k = 1:8, wss = wss)

p_elbow <- ggplot(elbow_df, aes(x = k, y = wss)) +
  geom_line(colour = "#1E3A5F", linewidth = 1.2) +
  geom_point(colour = "#DC2626", size = 4) +
  geom_vline(xintercept = 4, linetype = "dashed", colour = "#6B7280") +
  annotate("text", x = 4.2, y = max(wss) * 0.85, label = "Optimal: k=4",
           colour = "#6B7280", size = 4) +
  labs(title = "Elbow Method: Optimal Number of Driver Clusters",
       x = "Number of Clusters (k)",
       y = "Total Within-Cluster Sum of Squares") +
  theme_minimal(base_size = 12)

ggsave("../powerbi/elbow_method.png", p_elbow, width = 9, height = 6, dpi = 150)
print(p_elbow)


# ============================================================
# 4. K-MEANS CLUSTERING (k=4)
# ============================================================
set.seed(42)
km <- kmeans(cluster_data, centers = 4, nstart = 50, iter.max = 100)

df$cluster <- factor(km$cluster)

# Label clusters by risk profile
cluster_profiles <- df %>%
  group_by(cluster) %>%
  summarise(
    n_drivers        = n(),
    avg_risk_score   = mean(avg_trip_risk, na.rm = TRUE),
    avg_max_speed    = mean(avg_max_speed, na.rm = TRUE),
    avg_night_pct    = mean(avg_night_pct, na.rm = TRUE),
    avg_braking_rate = mean(harsh_braking_rate, na.rm = TRUE),
    avg_phone_events = mean(total_phone_events, na.rm = TRUE),
    claim_rate       = mean(had_claim)
  ) %>%
  arrange(avg_risk_score)

cat("\n=== Cluster Profiles ===\n")
print(cluster_profiles)

# Assign risk tier labels
risk_order <- cluster_profiles %>% arrange(avg_risk_score) %>% pull(cluster)
cluster_labels <- setNames(
  c("Tier 1 — Safe", "Tier 2 — Moderate", "Tier 3 — High Risk", "Tier 4 — Very High Risk"),
  as.character(risk_order)
)
df$risk_tier <- cluster_labels[as.character(df$cluster)]
df$risk_tier <- factor(df$risk_tier, levels = c("Tier 1 — Safe", "Tier 2 — Moderate",
                                                   "Tier 3 — High Risk", "Tier 4 — Very High Risk"))


# ============================================================
# 5. CLUSTER VISUALISATIONS
# ============================================================

# 5a. PCA visualisation of clusters
p_clusters <- fviz_cluster(
  km, data = cluster_data,
  geom = "point",
  ellipse.type = "convex",
  palette = c("#059669", "#F59E0B", "#EF4444", "#7F1D1D"),
  ggtheme = theme_minimal(base_size = 12),
  main = "K-Means Driver Segmentation (k=4) — PCA Projection"
)
ggsave("../powerbi/kmeans_clusters_pca.png", p_clusters, width = 10, height = 7, dpi = 150)
print(p_clusters)

# 5b. Claim rate by risk tier
tier_summary <- df %>%
  group_by(risk_tier) %>%
  summarise(
    n_drivers = n(),
    claim_rate = mean(had_claim),
    avg_risk   = mean(avg_trip_risk, na.rm = TRUE),
    avg_premium = mean(premium_annual, na.rm = TRUE)
  )

tier_colors <- c("Tier 1 — Safe" = "#059669", "Tier 2 — Moderate" = "#F59E0B",
                  "Tier 3 — High Risk" = "#EF4444", "Tier 4 — Very High Risk" = "#7F1D1D")

p_claim_tier <- ggplot(tier_summary, aes(x = risk_tier, y = claim_rate,
                                           fill = risk_tier)) +
  geom_col(width = 0.65, colour = "white") +
  geom_text(aes(label = sprintf("%.1f%%\nn=%d", claim_rate * 100, n_drivers)),
             vjust = -0.4, fontface = "bold", size = 4) +
  scale_fill_manual(values = tier_colors) +
  scale_y_continuous(labels = scales::percent_format(), limits = c(0, 0.8)) +
  labs(
    title = "Claim Rate by UBI Risk Tier",
    subtitle = "K-Means clustering on telematics behaviour metrics",
    x = "Risk Tier", y = "Claim Rate", fill = NULL
  ) +
  theme_minimal(base_size = 12) +
  theme(legend.position = "none")

ggsave("../powerbi/claim_rate_by_tier.png", p_claim_tier, width = 9, height = 6, dpi = 150)
print(p_claim_tier)

# 5c. Radar/spider chart: cluster behavioural profiles
radar_data <- df %>%
  group_by(risk_tier) %>%
  summarise(
    Speed         = scales::rescale(mean(avg_max_speed, na.rm = TRUE), to = c(0, 1)),
    Night_Driving = scales::rescale(mean(avg_night_pct, na.rm = TRUE), to = c(0, 1)),
    Harsh_Braking = scales::rescale(mean(harsh_braking_rate, na.rm = TRUE), to = c(0, 1)),
    Phone_Use     = scales::rescale(mean(total_phone_events, na.rm = TRUE), to = c(0, 1))
  ) %>%
  pivot_longer(-risk_tier, names_to = "metric", values_to = "value")

p_radar <- ggplot(radar_data, aes(x = metric, y = value, colour = risk_tier,
                                    group = risk_tier)) +
  geom_line(linewidth = 1.2) +
  geom_point(size = 3) +
  scale_colour_manual(values = tier_colors) +
  coord_polar() +
  labs(
    title = "Driver Behaviour Profile by Risk Tier",
    subtitle = "Normalised metrics (0=lowest, 1=highest risk)",
    x = NULL, y = NULL, colour = "Risk Tier"
  ) +
  theme_minimal(base_size = 11) +
  theme(legend.position = "right")

ggsave("../powerbi/behaviour_profile_radar.png", p_radar, width = 10, height = 7, dpi = 150)
print(p_radar)


# ============================================================
# 6. UBI PREMIUM RECOMMENDATION
# ============================================================
cat("\n=== UBI Premium Recommendation by Risk Tier ===\n")
cat("=" %+% strrep("=", 59), "\n")

rate_per_mile <- c("Tier 1 — Safe" = 0.04, "Tier 2 — Moderate" = 0.07,
                    "Tier 3 — High Risk" = 0.12, "Tier 4 — Very High Risk" = 0.18)

premium_rec <- df %>%
  group_by(risk_tier) %>%
  summarise(
    n_drivers       = n(),
    avg_miles       = mean(total_miles, na.rm = TRUE),
    avg_flat_premium = mean(premium_annual, na.rm = TRUE),
    claim_rate      = mean(had_claim)
  ) %>%
  mutate(
    rate_per_mile      = rate_per_mile[as.character(risk_tier)],
    avg_ubi_premium    = avg_miles * rate_per_mile,
    avg_premium_delta  = avg_ubi_premium - avg_flat_premium,
    pct_change         = (avg_ubi_premium / avg_flat_premium - 1) * 100
  )

for (i in seq_len(nrow(premium_rec))) {
  r <- premium_rec[i, ]
  cat(sprintf("  %s\n    Drivers: %d | Claim Rate: %.1f%%\n",
      r$risk_tier, r$n_drivers, r$claim_rate * 100))
  cat(sprintf("    Rate: $%.2f/mile | Avg UBI Premium: $%.0f | Delta: $%+.0f (%.1f%%)\n\n",
      r$rate_per_mile, r$avg_ubi_premium, r$avg_premium_delta, r$pct_change))
}

cat("=== Analysis Complete ===\n")
cat("Charts saved to ../powerbi/\n")

`%+%` <- function(a, b) paste0(a, b)
