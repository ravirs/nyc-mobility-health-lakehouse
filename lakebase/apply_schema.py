"""Apply a SQL file to the Lakebase project's Postgres database with a short-lived OAuth token.

    pip install "psycopg[binary]"
    python lakebase/apply_schema.py lakebase/schema.sql
    python lakebase/apply_schema.py lakebase/grant_app.sql --app-role <client id>
    python lakebase/apply_schema.py -e "SELECT count(*) FROM serving.nemt_rides"

Uses the Databricks CLI (already authenticated in the workspace Web Terminal) for the host,
the caller's identity and the credential, so no password is ever stored.
"""
from __future__ import annotations

import argparse
import json
import subprocess

import psycopg

ENDPOINT = "projects/access-ops/branches/production/endpoints/primary"


def cli(*args: str) -> dict:
    return json.loads(subprocess.check_output(["databricks", *args, "-o", "json"]))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("file", nargs="?")
    ap.add_argument("-e", "--execute")
    ap.add_argument("--endpoint", default=ENDPOINT)
    ap.add_argument("--database", default="databricks_postgres")
    ap.add_argument("--app-role", help="substituted for ${app_role} in the SQL")
    a = ap.parse_args()

    host = cli("postgres", "get-endpoint", a.endpoint)["status"]["hosts"]["host"]
    user = cli("current-user", "me")["userName"]
    token = cli("postgres", "generate-database-credential", a.endpoint)["token"]
    sql = a.execute or open(a.file).read()
    if a.app_role:
        sql = sql.replace("${app_role}", a.app_role)

    with psycopg.connect(host=host, dbname=a.database, user=user, password=token, sslmode="require", autocommit=True) as conn:
        cur = conn.execute(sql)
        if cur.description:
            print([d.name for d in cur.description])
            for row in cur.fetchmany(50):
                print(row)
        print("ok")


if __name__ == "__main__":
    main()
