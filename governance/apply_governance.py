# Databricks notebook source
# MAGIC %md
# MAGIC # Apply governance as code
# MAGIC Runs the SQL files in `governance/sql` (and optionally `governance/abac`) with `${env}`
# MAGIC substituted. Idempotent: safe to re-run after every deploy.
# MAGIC
# MAGIC | stage | files | when |
# MAGIC |---|---|---|
# MAGIC | `foundation` | 01 catalogs, 02 grants, 04 masks, 05 row filters | before the first pipeline run |
# MAGIC | `classify` | 10 tags (+ ABAC if enabled) | after the pipelines have created their tables |

# COMMAND ----------

dbutils.widgets.text("env", "dev")
dbutils.widgets.dropdown("stage", "foundation", ["foundation", "classify", "all"])
dbutils.widgets.dropdown("include_abac", "false", ["true", "false"])
dbutils.widgets.dropdown("skip_grants", "false", ["true", "false"])

env = dbutils.widgets.get("env")
stage = dbutils.widgets.get("stage")

# COMMAND ----------

import os
import re

here = os.getcwd()
files = []
if stage in ("foundation", "all"):
    files += ["sql/01_catalogs.sql", "sql/02_grants.sql", "sql/04_masks.sql", "sql/05_row_filters.sql"]
    if dbutils.widgets.get("skip_grants") == "true":
        files.remove("sql/02_grants.sql")
if stage in ("classify", "all"):
    files += ["sql/10_tags.sql"]
    if dbutils.widgets.get("include_abac") == "true":
        files += ["abac/policies.sql"]


def statements(sql: str):
    sql = re.sub(r"--[^\n]*", "", sql)
    # Split on semicolons that end a statement (not inside quotes).
    parts, buf, quote = [], [], None
    for ch in sql:
        if ch in ("'", "`") and quote in (None, ch):
            quote = None if quote == ch else ch
        if ch == ";" and quote is None:
            parts.append("".join(buf).strip()); buf = []
        else:
            buf.append(ch)
    parts.append("".join(buf).strip())
    return [p for p in parts if p]


failures = []
for f in files:
    for stmt in statements(open(os.path.join(here, f)).read().replace("${env}", env)):
        try:
            spark.sql(stmt)
            print(f"ok   {f}: {stmt.splitlines()[0][:100]}")
        except Exception as e:  # noqa: BLE001
            msg = " ".join(str(e).split())[:400]
            failures.append((f, stmt.splitlines()[0][:100], msg))
            print(f"FAIL {f}: {stmt.splitlines()[0][:100]}\n     {msg}")

# COMMAND ----------

if failures:
    raise Exception(f"{len(failures)} governance statements failed; see output above")
