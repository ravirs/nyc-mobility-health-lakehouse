"""Run SQL against a Databricks SQL warehouse from a terminal (laptop or the workspace Web Terminal).

    python scripts/run_sql.py -e "SELECT 1"
    python scripts/run_sql.py -f governance/abac/policies.sql --env dev

Statements are split on semicolons (quotes respected) and run one by one. ${env} is substituted.
Auth comes from the standard Databricks SDK config (CLI profile, env vars, or notebook context).
"""
from __future__ import annotations

import argparse
import re
import sys

from databricks.sdk import WorkspaceClient
from databricks.sdk.service.sql import StatementState


def split_statements(sql: str) -> list[str]:
    sql = re.sub(r"--[^\n]*", "", sql)
    parts, buf, quote = [], [], None
    for ch in sql:
        if ch in ("'", "`") and quote in (None, ch):
            quote = None if quote == ch else ch
        if ch == ";" and quote is None:
            parts.append("".join(buf).strip())
            buf = []
        else:
            buf.append(ch)
    parts.append("".join(buf).strip())
    return [p for p in parts if p]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("-e", "--execute", help="SQL text")
    ap.add_argument("-f", "--file", help="SQL file")
    ap.add_argument("--env", default="dev")
    ap.add_argument("--warehouse", help="warehouse id (default: first available)")
    ap.add_argument("--max-rows", type=int, default=50)
    args = ap.parse_args()

    sql = args.execute or open(args.file).read()
    sql = sql.replace("${env}", args.env)
    w = WorkspaceClient()
    wh = args.warehouse or next(iter(w.warehouses.list())).id

    failed = 0
    for stmt in split_statements(sql):
        head = " ".join(stmt.split())[:110]
        r = w.statement_execution.execute_statement(statement=stmt, warehouse_id=wh, wait_timeout="50s")
        while r.status.state in (StatementState.PENDING, StatementState.RUNNING):
            r = w.statement_execution.get_statement(r.statement_id)
        if r.status.state != StatementState.SUCCEEDED:
            failed += 1
            msg = r.status.error.message if r.status.error else r.status.state
            print(f"FAIL {head}\n     {' '.join(str(msg).split())[:500]}")
            continue
        print(f"ok   {head}")
        if r.manifest and r.manifest.schema and r.result and r.result.data_array:
            cols = [c.name for c in r.manifest.schema.columns]
            print("     " + " | ".join(cols))
            for row in r.result.data_array[: args.max_rows]:
                print("     " + " | ".join("" if v is None else str(v) for v in row))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
