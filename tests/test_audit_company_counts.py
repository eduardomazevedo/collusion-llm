"""Check the audit's company counts against transcript metadata."""

import os
import subprocess
import sys
from pathlib import Path

import pandas as pd
import yaml


def test_gol_group_includes_smiles_without_merging_company_ids(tmp_path):
    root = Path(__file__).resolve().parents[1]
    assets = tmp_path / "assets"
    datasets = tmp_path / "data/datasets"
    assets.mkdir()
    datasets.mkdir(parents=True)

    audit = pd.DataFrame(
        {
            "transcript_id": [1, 2, 3, 4, 5, 6],
            "T/F/N": ["T", "T", "T", "T", "F", "F"],
            "mean_score": [85, 84, 83, 82, 81, 80],
            "companyname": ["GOL", "GOL", "GOL", "Micron", "GOL", "Other"],
        }
    )
    # The published score bins require a 301-transcript audit.
    remaining = pd.DataFrame(
        {
            "transcript_id": range(7, 302),
            "T/F/N": "F",
            "mean_score": [76 + index / 100 for index in range(295)],
            "companyname": "Other",
        }
    )
    pd.concat([audit, remaining], ignore_index=True).to_excel(
        assets / "human_audit_final.xlsx", index=False
    )
    pd.DataFrame({
        "transcriptid": range(1, 303),
        "mean_score_ten_repeats": [75.5] * 300 + [85.5, 40.0],
    }).to_csv(datasets / "top_transcripts_data.csv", index=False)
    gol = "Gol Linhas Aéreas Inteligentes S.A."
    pd.DataFrame(
        {
            "transcriptid": [1, 2, 3, 4, 5, 6],
            "companyid": [10, 10, 11, 12, 10, 13],
            "companyname": [gol, gol, "Smiles S.A.", "Micron Technology", gol, "Other"],
        }
    ).to_feather(datasets / "transcript_detail.feather")

    subprocess.run(
        [sys.executable, "-m", "src.post_query.analysis.audit_analysis"],
        cwd=tmp_path,
        env={
            **os.environ,
            "ROOT": str(tmp_path),
            "PYTHONPATH": str(root),
            "MPLBACKEND": "Agg",
        },
        check=True,
    )

    stats = yaml.safe_load((tmp_path / "data/yaml/audit.yaml").read_text())
    assert stats["histogram_score_min"] == 75.5
    assert stats["score_min"] == 76
    histogram = pd.read_csv(tmp_path / "data/outputs/tables/human_audit_score_bins_10.csv")
    assert histogram["count"].tolist() == [300] + [0] * 8 + [1]
    companies = stats["true_positive_companies"]
    assert companies["unique_count"] == 3
    assert companies["gol_linhas_aereas_inteligentes_count"] == 2
    assert companies["smiles_count"] == 1
    assert companies["gol_group_count"] == 3
