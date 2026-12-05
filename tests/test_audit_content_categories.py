"""Check that Appendix C includes exactly the queries rated true discoveries."""

import os
import subprocess
import sys
from pathlib import Path

import pandas as pd
import yaml


def test_content_categories_match_audit(tmp_path):
    root = Path(__file__).resolve().parents[1]
    assets = tmp_path / "assets"
    assets.mkdir()
    pd.DataFrame({"query_id": [12, 34, 56], "T/F/N": ["T", "T", "F"]}).to_excel(
        assets / "human_audit_final.xlsx", index=False
    )
    labels = assets / "audit_content_categories.csv"
    command = [sys.executable, "-m", "src.post_query.analysis.audit_content_categories"]
    env = {**os.environ, "ROOT": str(tmp_path), "PYTHONPATH": str(root)}
    labels.write_text("query_id,category,description\n12,1,\n34,6,Other content\n")
    subprocess.run(command, cwd=tmp_path, env=env, check=True)
    stats = yaml.safe_load((tmp_path / "data/yaml/audit_content_categories.yaml").read_text())
    assert stats["category_1"] == {"count": 1, "percentage": 50.0, "query_ids": "12"}
    assert stats["category_6"]["entries"] == "Other content [34]"
    assert stats["main_categories_pct"] == 50

    labels.write_text("query_id,category,description\n12,1,\n56,6,Other content\n")
    result = subprocess.run(command, cwd=tmp_path, env=env, capture_output=True, text=True)
    assert result.returncode != 0
    assert "1 missing and 1 extra queries" in result.stderr
