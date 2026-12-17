from datetime import datetime

from src.common.nemt_generator import Zone, generate, write_csvs

ZONES = [Zone(1, "EWR"), Zone(3, "Bronx"), Zone(4, "Manhattan"), Zone(7, "Queens"), Zone(11, "Brooklyn"), Zone(18, "Bronx")]


def test_generate_is_deterministic():
    a = generate(ZONES, n_patients=20, seed=7)
    b = generate(ZONES, n_patients=20, seed=7)
    assert a == b


def test_referential_integrity():
    d = generate(ZONES, n_patients=30, n_facilities=5)
    pids = {p["Id"] for p in d["patients"]}
    oids = {o["Id"] for o in d["organizations"]}
    eids = {e["Id"] for e in d["encounters"]}
    for r in d["nemt_rides"]:
        assert r["PATIENT_ID"] in pids
        assert r["ORGANIZATION_ID"] in oids
        assert r["ENCOUNTER_ID"] in eids


def test_ride_timestamps_are_ordered_and_excludes_airport_zone():
    d = generate(ZONES, n_patients=30)
    assert all(p["BOROUGH"] != "EWR" for p in d["patients"])
    for r in d["nemt_rides"]:
        assert datetime.fromisoformat(r["SCHEDULED_PICKUP_TS"]) < datetime.fromisoformat(r["APPOINTMENT_TS"])
        assert datetime.fromisoformat(r["ACTUAL_PICKUP_TS"]) < datetime.fromisoformat(r["DROPOFF_TS"])


def test_ssns_are_never_real():
    d = generate(ZONES, n_patients=50)
    assert all(p["SSN"].startswith("999-") for p in d["patients"])


def test_write_csvs(tmp_path):
    d = generate(ZONES, n_patients=5)
    paths = write_csvs(d, str(tmp_path), "batch_001")
    assert set(paths) == {"patients", "organizations", "encounters", "nemt_rides"}
    assert (tmp_path / "patients" / "batch_001.csv").read_text().startswith("Id,BIRTHDATE,SSN")
