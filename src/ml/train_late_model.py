# Databricks notebook source
# MAGIC %md
# MAGIC # NEMT late-arrival classifier
# MAGIC
# MAGIC Predicts, **at booking time**, whether a non-emergency medical ride will drop the patient off after
# MAGIC the appointment starts. Only features known when the ride is booked are used (no actual pickup
# MAGIC times), so the model could drive "book earlier" nudges in the Access Ops app.
# MAGIC
# MAGIC - Features: appointment hour and weekday, pickup/facility borough, cross-borough flag, vendor, and the
# MAGIC   **real taxi travel-time distribution** for that zone pair and hour (median, p90, spread) from
# MAGIC   `mobility_<env>.gold`. This is the mobility domain feeding the health domain.
# MAGIC - Tracked with MLflow, registered in Unity Catalog as `health_<env>.ml.nemt_late_model` with alias
# MAGIC   `champion`, so model access is governed like any table.
# MAGIC - Health data is synthetic, so expect modest lift: lateness is mostly simulated pickup noise.

# COMMAND ----------

# MAGIC %pip install -q scikit-learn mlflow
# MAGIC %restart_python

# COMMAND ----------

dbutils.widgets.text("env", "dev")
env = dbutils.widgets.get("env")
health, mobility = f"health_{env}", f"mobility_{env}"
model_name = f"{health}.ml.nemt_late_model"

# COMMAND ----------

df = spark.sql(f"""
  WITH zones AS (SELECT location_id, borough FROM {mobility}.gold.dim_zone WHERE __END_AT IS NULL)
  SELECT
    r.ride_id,
    hour(r.appointment_ts)                         AS appt_hour,
    dayofweek(r.appointment_ts)                    AS appt_dow,
    coalesce(pz.borough, 'Unknown')                AS pickup_borough,
    coalesce(dz.borough, 'Unknown')                AS facility_borough,
    CAST(pz.borough <> dz.borough AS INT)          AS cross_borough,
    r.vendor,
    t.median_duration_min                          AS zone_median_min,
    t.p90_duration_min                             AS zone_p90_min,
    t.p90_duration_min - t.median_duration_min     AS zone_spread_min,
    CAST(r.minutes_late > 0 AS INT)                AS late
  FROM {health}.gold.fct_nemt_rides r
  LEFT JOIN zones pz ON pz.location_id = r.pu_location_id
  LEFT JOIN zones dz ON dz.location_id = r.do_location_id
  LEFT JOIN {mobility}.gold.fct_zone_pair_travel_time t
    ON t.pu_location_id = r.pu_location_id AND t.do_location_id = r.do_location_id
   AND t.hour_of_day = hour(r.appointment_ts)
""").toPandas()
print(len(df), "rides; late rate", round(df.late.mean(), 3))

# COMMAND ----------

import mlflow
from mlflow.models import infer_signature
from sklearn.compose import ColumnTransformer
from sklearn.ensemble import HistGradientBoostingClassifier
from sklearn.impute import SimpleImputer
from sklearn.metrics import average_precision_score, roc_auc_score
from sklearn.model_selection import train_test_split
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder

mlflow.set_registry_uri("databricks-uc")
user = spark.sql("SELECT current_user()").first()[0]
mlflow.set_experiment(f"/Users/{user}/nemt_late_model_{env}")

cat = ["pickup_borough", "facility_borough", "vendor"]
num = ["appt_hour", "appt_dow", "cross_borough", "zone_median_min", "zone_p90_min", "zone_spread_min"]
X, y = df[cat + num], df["late"]
X_train, X_test, y_train, y_test = train_test_split(X, y, test_size=0.2, random_state=42, stratify=y)

model = Pipeline([
    ("prep", ColumnTransformer([
        ("cat", OneHotEncoder(handle_unknown="ignore"), cat),
        ("num", SimpleImputer(strategy="median"), num),
    ])),
    ("clf", HistGradientBoostingClassifier(max_iter=200, learning_rate=0.05, random_state=42)),
])

with mlflow.start_run(run_name=f"hgb_{env}") as run:
    model.fit(X_train, y_train)
    p = model.predict_proba(X_test)[:, 1]
    metrics = {
        "test_auc": roc_auc_score(y_test, p),
        "test_avg_precision": average_precision_score(y_test, p),
        "base_rate": float(y_test.mean()),
        "rows": float(len(df)),
    }
    mlflow.log_params({"model": "HistGradientBoostingClassifier", "max_iter": 200, "learning_rate": 0.05})
    mlflow.log_metrics(metrics)
    mlflow.set_tags({"data_domain": "health", "training_data": f"{health}.gold.fct_nemt_rides", "synthetic": "true"})
    info = mlflow.sklearn.log_model(
        model, name="model", input_example=X_test.head(5),
        signature=infer_signature(X_test, p), registered_model_name=model_name,
    )
print({k: round(v, 4) for k, v in metrics.items()})

# COMMAND ----------

from mlflow import MlflowClient

client = MlflowClient()
version = info.registered_model_version
client.set_registered_model_alias(model_name, "champion", version)
client.update_registered_model(model_name, description=(
    "Predicts whether an NEMT ride will arrive after the appointment, from booking-time features and "
    "real NYC taxi travel-time distributions. Trained on synthetic health data."))
client.set_registered_model_tag(model_name, "data_domain", "health")
client.set_registered_model_tag(model_name, "sensitivity", "restricted")
print(f"{model_name} v{version} -> alias champion")

# COMMAND ----------

# Batch scoring check: score with the registered champion, exactly as a downstream job would.
champion = mlflow.sklearn.load_model(f"models:/{model_name}@champion")
sample = X_test.head(1000).copy()
sample["p_late"] = champion.predict_proba(sample)[:, 1]
print(sample.groupby("pickup_borough")["p_late"].mean().round(3).to_dict())
dbutils.notebook.exit(f"auc={metrics['test_auc']:.3f} version={version}")
