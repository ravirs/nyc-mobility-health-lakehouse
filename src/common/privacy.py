"""Privacy helpers shared by pipelines and tests (pure Python, no Spark needed)."""
from __future__ import annotations

from typing import Iterable, Mapping

DEFAULT_K = 11  # CMS-style small cell suppression threshold


def suppress_small_cells(rows: Iterable[Mapping], count_key: str = "patient_count", k: int = DEFAULT_K) -> list[dict]:
    """Drop aggregate rows whose population is below k.

    The exchange pipeline applies the same rule in SQL (HAVING count >= k) and then
    asserts it with a fail-mode expectation, so a bug in one layer cannot leak a small cell.
    """
    if k < 2:
        raise ValueError("k must be at least 2 for suppression to mean anything")
    return [dict(r) for r in rows if r[count_key] >= k]


def generalize_birthdate(birthdate: str | None) -> str | None:
    """Reduce an ISO date (yyyy-mm-dd) to its year, the Safe Harbor style generalization."""
    if not birthdate:
        return None
    return birthdate[:4]


def mask_value(value: str | None, can_see: bool) -> str | None:
    """Python mirror of governance.mask_direct_identifier, used for unit tests and the app."""
    if value is None or can_see:
        return value
    return "***REDACTED***"
