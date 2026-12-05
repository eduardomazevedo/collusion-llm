"""Integration checks for the manuscript summary statistics."""

import os
import subprocess
import sys
from pathlib import Path

import pytest
import yaml


def test_benchmark_validation_rate_ratio(tmp_path):
    root = Path(__file__).resolve().parents[1]
    inputs = (
        "data/datasets/main_analysis_dataset.feather",
        "data/datasets/human_ratings.csv",
        "data/datasets/top_transcripts_data.csv",
        "data/raw/human_ratings/acl_scores.csv",
        "assets/human_audit_final.xlsx",
    )
    if any(not (root / path).is_file() for path in inputs):
        pytest.skip("Requires the local replication data")

    (tmp_path / "data").mkdir()
    (tmp_path / "data/datasets").symlink_to(root / "data/datasets", target_is_directory=True)
    (tmp_path / "data/raw").symlink_to(root / "data/raw", target_is_directory=True)
    (tmp_path / "assets").symlink_to(root / "assets", target_is_directory=True)
    subprocess.run(
        [sys.executable, "-m", "src.post_query.analysis.summary_stats"],
        cwd=tmp_path,
        env={**os.environ, "ROOT": str(tmp_path), "PYTHONPATH": str(root)},
        check=True,
    )

    summary = yaml.safe_load((tmp_path / "data/yaml/summary_stats.yaml").read_text())
    stats = summary["tagging_performance"]
    collusive_rate = (
        stats["benchmark_collusive_validated_count"] / stats["human_benchmark_tagged_count"]
    )
    noncollusive_rate = (
        stats["benchmark_not_collusive_validated_count"] / stats["benchmark_not_collusive_count"]
    )
    expected_ratio = collusive_rate / noncollusive_rate
    assert stats["benchmark_validation_rate_ratio"] == pytest.approx(expected_ratio)
    assert stats["llm_validation_filter_out_rate_pct"] == pytest.approx(
        100 * (stats["llm_validation_available"] - stats["llm_validation_tagged"])
        / stats["llm_validation_available"]
    )
