"""Data contracts are validated in CI so a product cannot ship without an owner, grain and privacy rules."""
import glob
import os

import yaml

ROOT = os.path.join(os.path.dirname(__file__), "..")
CONTRACTS = sorted(glob.glob(os.path.join(ROOT, "contracts/*.yml")))
FORBIDDEN = {"patient_id", "ssn", "first_name", "last_name", "address", "birth_date"}


def test_contracts_exist():
    assert CONTRACTS


def test_contract_shape_and_privacy():
    for path in CONTRACTS:
        c = yaml.safe_load(open(path))
        for key in ("product", "version", "owner", "grain", "columns", "consumers"):
            assert key in c, f"{path}: missing {key}"
        names = {col["name"] for col in c["columns"]}
        assert set(c["grain"]) <= names, f"{path}: grain columns must be declared"
        assert not names & FORBIDDEN, f"{path}: direct identifiers in a data product"
        if c.get("privacy", {}).get("derived_from_phi"):
            assert c["privacy"]["k_anonymity"] >= 11
            assert "patient_count" in names


def test_evidence_floor_matches_pipeline():
    """The minimum sample promised in a contract is the one the pipeline enforces."""
    pipelines = yaml.safe_load(open(os.path.join(ROOT, "resources/pipelines.yml")))
    config = pipelines["resources"]["pipelines"]["exchange_pipeline"]["configuration"]
    sql = open(os.path.join(ROOT, "src/pipelines/exchange/01_products.sql")).read()
    c = yaml.safe_load(open(os.path.join(ROOT, "contracts/zone_access_metrics.yml")))
    evidence = c["evidence"]
    assert int(config["min_zone_trips"]) == evidence["minimum"]
    assert evidence["support_column"] in {col["name"] for col in c["columns"]}
    assert f"EXPECT ({evidence['support_column']} >= ${{min_zone_trips}}) ON VIOLATION FAIL UPDATE" in sql


def test_contract_matches_sql():
    sql = open(os.path.join(ROOT, "src/pipelines/exchange/01_products.sql")).read()
    for path in CONTRACTS:
        c = yaml.safe_load(open(path))
        assert f"products.{c['product']}" in sql
        for col in c["columns"]:
            assert col["name"] in sql, f"{c['product']}.{col['name']} not produced by SQL"
