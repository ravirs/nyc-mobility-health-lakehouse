# Databricks notebook source
# MAGIC %md
# MAGIC # Create audit, lineage and cost views
# MAGIC Non-fatal: a missing system table is reported, not raised, so the daily job keeps running
# MAGIC on workspaces where system tables are not enabled.

# COMMAND ----------

dbutils.widgets.text("env", "dev")
env = dbutils.widgets.get("env")

import os
import re

sql = open(os.path.join(os.getcwd(), "sql", "audit_views.sql")).read().replace("${env}", env)
sql = re.sub(r"--[^\n]*", "", sql)
for stmt in [s.strip() for s in sql.split(";") if s.strip()]:
    name = stmt.split("VIEW", 1)[1].split()[0]
    try:
        spark.sql(stmt)
        print(f"ok   {name}")
    except Exception as e:  # noqa: BLE001
        print(f"skip {name}: {str(e).splitlines()[0]}")
