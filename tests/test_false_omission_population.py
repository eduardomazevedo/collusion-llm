"""Check that Table 5 weights the audit using the nonvalidated population."""

import os
import subprocess
import sys
from pathlib import Path

import pandas as pd
import pytest


def test_omission_population_uses_analysis_scores_and_validation(tmp_path):
    root = Path(__file__).resolve().parents[1]
    assets = tmp_path / "assets"
    datasets = tmp_path / "data/datasets"
    assets.mkdir()
    datasets.mkdir(parents=True)
    pd.DataFrame(
        {
            "transcriptid": range(1, 13),
            "original_score": [75, 80, 70, 74, 65, 69, 50, 64, 49, 5, 0, 90],
            "llm_flag": [True, True] + [False] * 9 + [True],
            "llm_validation_flag": [False, False] + [None] * 9 + [True],
        }
    ).to_feather(datasets / "main_analysis_dataset.feather")
    pd.DataFrame(
        {
            "transcriptid": range(1, 11),
            "stratum": [
                label
                for label in [
                    "Originally flagged but not validated",
                    "Original score 70--74",
                    "Original score 65--69",
                    "Original score 50--64",
                    "Original score 0--49",
                ]
                for _ in range(2)
            ],
        }
    ).to_csv(assets / "false_negative_audit_sample.csv", index=False)
    pd.DataFrame({"transcriptid": range(1, 11), "expert_rating": ["T"] * 2 + ["F"] * 6 + ["T"] * 2}).to_csv(
        assets / "false_negative_audit_results.csv", index=False
    )
    subprocess.run(
        [sys.executable, "-m", "src.post_query.analysis.false_negative_rate_analysis"],
        cwd=tmp_path,
        env={**os.environ, "ROOT": str(tmp_path), "PYTHONPATH": str(root)},
        check=True,
    )
    table = pd.read_csv(tmp_path / "data/outputs/tables/false_negative_rate_estimates.csv")
    assert table["population_size"].tolist() == [2, 2, 2, 2, 3, 11]
    assert table.iloc[-1]["false_negative_rate"] == pytest.approx(5 / 11)
    # With two audits per stratum, the Wilson margin at either boundary
    # is z² / (2 + z²). Only all-positive strata contribute below the
    # estimate (weights 2/11 and 3/11), and all-zero strata contribute above.
    z_squared = 1.959963984540054 ** 2
    margin = z_squared / (2 + z_squared)
    aggregate = table.iloc[-1]
    assert aggregate["false_negative_rate_ci_lower"] == pytest.approx(
        (5 - margin * (2**2 + 3**2)**0.5) / 11
    )
    assert aggregate["false_negative_rate_ci_upper"] == pytest.approx(
        (5 + margin * (3 * 2**2)**0.5) / 11
    )
