"""Create (or update) the "NYC Care Access" Genie space from genie/space.json with the Databricks CLI.

    python genie/create_space.py --env dev

Genie only sees exchange products and mobility gold: no table in the space can return patient-level
data, so natural-language questions cannot leak PHI regardless of how they are phrased.
"""
from __future__ import annotations

import argparse
import json
import pathlib
import subprocess

HERE = pathlib.Path(__file__).parent


def cli(*args: str) -> dict:
    r = subprocess.run(["databricks", *args, "-o", "json"], capture_output=True, text=True)
    if r.returncode:
        raise SystemExit(f"databricks {args[0]} {args[1] if len(args) > 1 else ''} failed: {r.stderr.strip()}")
    out = r.stdout
    return json.loads(out) if out.strip() else {}


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--env", default="dev")
    ap.add_argument("--warehouse", default="Serverless Starter Warehouse")
    a = ap.parse_args()

    space = json.loads((HERE / "space.json").read_text().replace("${env}", a.env))
    space["data_sources"]["tables"].sort(key=lambda t: t["identifier"])
    title = f"NYC Care Access ({a.env})"
    wh = next(w["id"] for w in cli("warehouses", "list") if w["name"] == a.warehouse)
    existing = [s for s in cli("genie", "list-spaces").get("spaces", []) if s.get("title") == title]
    body = {"title": title, "warehouse_id": wh, "serialized_space": json.dumps(space),
            "description": "Ask about travel time to care and NEMT punctuality by NYC zone. Synthetic health data; k-anonymous products only."}
    if existing:
        sid = existing[0]["space_id"]
        cli("genie", "update-space", sid, "--json", json.dumps(body))
    else:
        sid = cli("genie", "create-space", wh, json.dumps(space), "--title", title,
                  "--json", json.dumps({"description": body["description"]}))["space_id"]
    print(f"Genie space {title}: {sid}")


if __name__ == "__main__":
    main()
