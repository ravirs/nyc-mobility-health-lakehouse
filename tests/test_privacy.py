import pytest

from src.common.privacy import generalize_birthdate, mask_value, suppress_small_cells


def test_small_cells_are_suppressed():
    rows = [{"zone": 1, "patient_count": 10}, {"zone": 2, "patient_count": 11}, {"zone": 3, "patient_count": 500}]
    assert [r["zone"] for r in suppress_small_cells(rows)] == [2, 3]


def test_k_must_be_meaningful():
    with pytest.raises(ValueError):
        suppress_small_cells([], k=1)


def test_birthdate_generalized_to_year():
    assert generalize_birthdate("1961-07-04") == "1961"
    assert generalize_birthdate(None) is None


def test_mask_value():
    assert mask_value("Ana", can_see=True) == "Ana"
    assert mask_value("Ana", can_see=False) == "***REDACTED***"
    assert mask_value(None, can_see=False) is None
