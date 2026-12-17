"""Synthetic NYC patients, facilities, encounters and NEMT rides.

Pure standard library so it runs on serverless, locally and in CI. Column names follow
Synthea's CSV export (Id, BIRTHDATE, SSN, FIRST, LAST, ...) so real Synthea output can be
swapped in for patients/encounters/organizations without changing the pipelines.
"""
from __future__ import annotations

import csv
import math
import os
import random
import uuid
from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Callable, Sequence

FIRST = ["Ana", "Luis", "Mei", "Omar", "Grace", "Ivan", "Priya", "Kwame", "Sofia", "Daniel", "Aisha", "Chen", "Maria", "John", "Fatima"]
LAST = ["Garcia", "Chen", "Smith", "Rodriguez", "Khan", "Williams", "Nguyen", "Brown", "Lopez", "Patel", "Johnson", "Kim", "Diaz"]
FACILITY_KINDS = ["Hospital", "Community Health Center", "Dialysis Center", "Medical Center", "Clinic"]
ENCOUNTER_TYPES = [("ambulatory", 0.55), ("outpatient", 0.25), ("wellness", 0.12), ("dialysis", 0.08)]


@dataclass(frozen=True)
class Zone:
    location_id: int
    borough: str


# Mean pickup delay (minutes) by NEMT vendor.
VENDOR_DELAY_MIN = {"MedRide": 2.0, "CareCab": 6.0, "BoroughTransit": 12.0}


def _default_travel_minutes(rng: random.Random) -> Callable[[Zone, Zone, int], float]:
    def travel(pu: Zone, do: Zone, hour: int) -> float:
        base = 12 if pu.location_id == do.location_id else (22 if pu.borough == do.borough else 40)
        rush = 1.35 if hour in (7, 8, 9, 16, 17, 18) else 1.0
        return max(4.0, rng.lognormvariate(math.log(base * rush), 0.35))
    return travel


def _weighted(rng: random.Random, options: Sequence[tuple[str, float]]) -> str:
    return rng.choices([o for o, _ in options], weights=[w for _, w in options])[0]


def generate(
    zones: Sequence[Zone],
    n_patients: int = 1000,
    n_facilities: int = 40,
    rides_per_patient: tuple[int, int] = (2, 30),
    start: datetime = datetime(2024, 1, 1),
    days: int = 90,
    seed: int = 42,
    travel_minutes: Callable[[Zone, Zone, int], float] | None = None,
) -> dict[str, list[dict]]:
    """Return {'patients', 'organizations', 'encounters', 'nemt_rides'} as lists of dicts."""
    if not zones:
        raise ValueError("need at least one zone")
    rng = random.Random(seed)
    travel = travel_minutes or _default_travel_minutes(rng)
    zones = [z for z in zones if z.borough not in ("Unknown", "N/A", "EWR")] or list(zones)

    organizations = []
    for i in range(n_facilities):
        z = rng.choice(zones)
        organizations.append({
            "Id": str(uuid.UUID(int=rng.getrandbits(128))),
            "NAME": f"{z.borough} {rng.choice(FACILITY_KINDS)} {i + 1}",
            "LOCATION_ID": z.location_id,
            "BOROUGH": z.borough,
            "CITY": "New York",
            "STATE": "NY",
        })

    patients, encounters, rides = [], [], []
    for _ in range(n_patients):
        home = rng.choice(zones)
        pid = str(uuid.UUID(int=rng.getrandbits(128)))
        birth = datetime(1935, 1, 1) + timedelta(days=rng.randint(0, 365 * 70))
        patients.append({
            "Id": pid,
            "BIRTHDATE": birth.date().isoformat(),
            "SSN": f"999-{rng.randint(10, 99)}-{rng.randint(1000, 9999)}",  # 999 prefix: never a real SSN
            "FIRST": rng.choice(FIRST),
            "LAST": rng.choice(LAST),
            "GENDER": rng.choice(["F", "M"]),
            "ADDRESS": f"{rng.randint(1, 999)} Synthetic St",
            "BOROUGH": home.borough,
            "HOME_LOCATION_ID": home.location_id,
            "MEDICAID": rng.random() < 0.6,
        })
        # Patients mostly use a facility in their own borough.
        same = [o for o in organizations if o.get("BOROUGH") == home.borough]
        usual = rng.choice(same or organizations)
        for _ in range(rng.randint(*rides_per_patient)):
            enc_type = _weighted(rng, ENCOUNTER_TYPES)
            org = usual if rng.random() < 0.8 else rng.choice(organizations)
            appt = start + timedelta(days=rng.randrange(days), hours=rng.choice(range(7, 18)), minutes=rng.choice([0, 15, 30, 45]))
            fac_zone = Zone(org["LOCATION_ID"], org["BOROUGH"])
            planned = travel(home, fac_zone, appt.hour)
            sched_pickup = appt - timedelta(minutes=round(planned + 15))
            # Operational signal for the late-arrival model: vendors differ in reliability and
            # rush-hour pickups slip further. Everything else is noise.
            vendor = rng.choice(list(VENDOR_DELAY_MIN))
            rush = appt.hour in (7, 8, 9, 16, 17)
            pickup_delay = max(0.0, rng.gauss(VENDOR_DELAY_MIN[vendor] + (6 if rush else 0), 8))
            actual_minutes = travel(home, fac_zone, appt.hour)
            actual_pickup = sched_pickup + timedelta(minutes=pickup_delay)
            dropoff = actual_pickup + timedelta(minutes=actual_minutes)
            late_min = (dropoff - appt).total_seconds() / 60
            no_show = late_min > 30 or rng.random() < 0.03
            eid = str(uuid.UUID(int=rng.getrandbits(128)))
            encounters.append({
                "Id": eid,
                "START": appt.isoformat(),
                "PATIENT": pid,
                "ORGANIZATION": org["Id"],
                "ENCOUNTERCLASS": enc_type,
                "STATUS": "no_show" if no_show else "completed",
            })
            rides.append({
                "RIDE_ID": str(uuid.UUID(int=rng.getrandbits(128))),
                "ENCOUNTER_ID": eid,
                "PATIENT_ID": pid,
                "ORGANIZATION_ID": org["Id"],
                "PU_LOCATION_ID": home.location_id,
                "DO_LOCATION_ID": org["LOCATION_ID"],
                "APPOINTMENT_TS": appt.isoformat(),
                "SCHEDULED_PICKUP_TS": sched_pickup.isoformat(),
                "ACTUAL_PICKUP_TS": actual_pickup.isoformat(),
                "DROPOFF_TS": dropoff.isoformat(),
                "VENDOR": vendor,
            })
    return {"patients": patients, "organizations": organizations, "encounters": encounters, "nemt_rides": rides}


def write_csvs(data: dict[str, list[dict]], out_dir: str, batch: str) -> dict[str, str]:
    """Write each entity to <out_dir>/<entity>/<batch>.csv and return the paths."""
    paths = {}
    for entity, rows in data.items():
        if not rows:
            continue
        folder = os.path.join(out_dir, entity)
        os.makedirs(folder, exist_ok=True)
        path = os.path.join(folder, f"{batch}.csv")
        with open(path, "w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
            w.writeheader()
            w.writerows(rows)
        paths[entity] = path
    return paths
