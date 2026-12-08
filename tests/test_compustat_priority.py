"""Unit tests for Compustat US vs. Global source priority."""

import pandas as pd

from src.pre_query.compustat.company_year_dataset import combine_us_global_compustat


def test_combine_us_global_compustat_resolves_priority_per_variable():
    us_df = pd.DataFrame({
        "gvkey": ["001000", "002000", "003000"],
        "fyear": pd.Series([2020, 2020, 2020], dtype="Int64"),
        "conm": ["Firm A", "Firm B", "Firm C"],
        "emp": pd.Series([5.0, pd.NA, 12.0], dtype="Float64"),
        "mkvalt": pd.Series([100.0, 200.0, 300.0], dtype="Float64"),
        "indfmt": pd.Categorical(["INDL", "INDL", "INDL"]),
    })
    global_df = pd.DataFrame({
        "gvkey": ["001000", "002000", "004000"],
        "fyear": pd.Series([2020, 2020, 2020], dtype="Int64"),
        "conm": ["Firm A", "Firm B", "Firm D"],
        "emp": pd.Series([99.0, 10.0, 25.0], dtype="Float64"),
        "curcd": pd.Categorical(["EUR", "GBP", "JPY"]),
        "indfmt": pd.Categorical(["FS", "FS", "INDL"]),
    })

    combined = combine_us_global_compustat(us_df, global_df).set_index(["gvkey", "fyear"])

    assert len(combined) == 4

    # Overlap 1: US wins on shared fields (emp, indfmt), keeps US-only mkvalt, falls back to Global curcd
    row1 = combined.loc[("001000", 2020)]
    assert row1["emp"] == 5.0
    assert row1["mkvalt"] == 100.0
    assert row1["curcd"] == "EUR"
    assert row1["indfmt"] == "INDL"

    # Overlap 2: US emp is NA, so Global emp is used as fallback while keeping US mkvalt
    row2 = combined.loc[("002000", 2020)]
    assert row2["emp"] == 10.0
    assert row2["mkvalt"] == 200.0
    assert row2["curcd"] == "GBP"

    # Non-overlapping rows preserved
    assert combined.loc[("003000", 2020)]["mkvalt"] == 300.0
    assert pd.isna(combined.loc[("003000", 2020)]["curcd"])
    assert combined.loc[("004000", 2020)]["curcd"] == "JPY"
    assert pd.isna(combined.loc[("004000", 2020)]["mkvalt"])
