"""Check that Figure 6 and its manuscript statistics use the same data."""

import os
import subprocess
import sys
from pathlib import Path

import pandas as pd
import pytest
import yaml


def test_high_collusion_sic_statistics(tmp_path):
    root = Path(__file__).resolve().parents[1]
    paths = ("data/outputs/tables/detailed_industry_results.csv", "data/datasets/main_analysis_dataset.feather")
    for path in paths:
        if not (root / path).is_file():
            pytest.skip("Requires the local replication data")
        (tmp_path / path).parent.mkdir(parents=True, exist_ok=True)
        (tmp_path / path).symlink_to(root / path)

    subprocess.run(
        [sys.executable, "-m", "src.post_query.analysis.correlates_segments"],
        cwd=tmp_path,
        env={**os.environ, "ROOT": str(tmp_path), "PYTHONPATH": str(root), "MPLBACKEND": "Agg"},
        check=True,
    )

    stats = yaml.safe_load((tmp_path / "data/yaml/high_collusion_sic.yaml").read_text())
    assert 0 < stats["plotted_count"] <= stats["selected_count"]
    assert 0 <= stats["at_or_below_average_count"] <= stats["plotted_count"]
    industry = pd.read_csv(root / paths[0])
    pulp = industry.loc[industry["classification_system"].eq("sic") & industry["code"].eq("0261")]
    pulp = pulp.sort_values("level", ascending=False).iloc[0]
    pulp_rate = round(pulp["n_llm_flagged"] / pulp["n_transcripts"] * 100, 2)
    corpus_rate = pd.read_feather(root / paths[1], columns=["llm_flag"])["llm_flag"].mean() * 100
    assert stats["pulp_glass_paper_max_ratio"] == pytest.approx(pulp_rate / corpus_rate)
