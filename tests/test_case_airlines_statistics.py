"""Check that the airline case uses canonical identifiers and stage flags."""

import os
import subprocess
import sys
from pathlib import Path

import pandas as pd
import yaml


def test_airline_count_by_year_and_validation_stage(tmp_path):
    root = Path(__file__).resolve().parents[1]
    datasets = tmp_path / "data/datasets"
    datasets.mkdir(parents=True)
    pd.DataFrame(
        {
            "companyid": [10127886, 10127886, 10127886, 371065, 229135625],
            "mostimportantdateutc": pd.to_datetime(
                ["2012-12-31", "2016-01-01", "2022-01-01", "2017-01-01", "2015-12-07"]
            ),
            "llm_flag": [True, False, True, True, True],
            "llm_validation_flag": [True, None, False, True, True],
        }
    ).to_feather(datasets / "main_analysis_dataset.feather")
    subprocess.run(
        [sys.executable, "-m", "src.post_query.analysis.case_airlines_transcript_stats"],
        cwd=tmp_path,
        env={**os.environ, "ROOT": str(tmp_path), "PYTHONPATH": str(root)},
        check=True,
    )

    stats = yaml.safe_load((tmp_path / "data/yaml/case_airlines_transcript_stats.yaml").read_text())
    assert stats["gol"]["flagged"] == {
        "total": 2,
        "case_period_count": 1,
        "count_in_2022_2023": 1,
        "by_year": "2012 (1), 2022 (1)",
    }
    assert stats["gol"]["validated"]["by_year"] == "2012 (1)"
    assert stats["latam"]["validated"]["total"] == 1
    assert stats["latam"]["validated"]["case_period_count"] == 0
