"""Check that the submission scatter only uses the original flagged sample."""

import os
import subprocess
import sys
from pathlib import Path

import pandas as pd


def test_flagged_scatter_uses_only_original_validation_sample(tmp_path):
    root = Path(__file__).resolve().parents[1]
    datasets = tmp_path / "data/datasets"
    datasets.mkdir(parents=True)
    pd.DataFrame(
        {
            "transcriptid": [1, 2, 3, 4, 5],
            "original_score": [75, 80, 90, 70, 95],
            "llm_flag": [True, True, True, False, True],
            "llm_validation_flag": [False, True, True, True, True],
            "human_audit_flag": [None, False, True, True, False],
        }
    ).to_feather(datasets / "main_analysis_dataset.feather")
    pd.DataFrame(
        {
            "transcriptid": [1, 2, 3, 4],
            "mean_score_ten_repeats": [50, 83, 88, 85],
        }
    ).to_csv(datasets / "top_transcripts_data.csv", index=False)

    result = subprocess.run(
        [sys.executable, "-m", "src.post_query.analysis.fig_scatter_scores_flagged"],
        cwd=tmp_path,
        env={
            **os.environ,
            "ROOT": str(tmp_path),
            "PYTHONPATH": str(root),
            "MPLBACKEND": "Agg",
        },
        capture_output=True,
        text=True,
        check=True,
    )
    assert "Plotting 3 transcripts with eleven-query mean scores" in result.stdout
    for group in ["LLM Flagged Only", "LLM Validated", "Audit Validated"]:
        assert f"  {group}: 1" in result.stdout.splitlines()

    figures = tmp_path / "data/outputs/figures"
    stem = "scatter_scores_original_vs_mean_flagged"
    assert {path.name for path in figures.iterdir()} == {
        f"{stem}_1x1.pdf",
        f"{stem}_1x1.png",
        f"{stem}_16x9.pdf",
        f"{stem}_16x9.png",
        f"{stem}.txt",
    }
