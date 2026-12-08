"""Mixed votes contribute to both the prompt metrics and the appendix table."""

import pandas as pd

from src.post_query.benchmarking.prompts_benchmark import (
    compute_metrics_for_prompt,
    compute_pooled_metrics_for_row,
)


def test_mixed_vote_majorities():
    scores = pd.DataFrame({
        "prompt": ["SimpleFlagV1"] * 3,
        "llm_flag": [6 / 11, 5 / 11, None],
        "llm_score": [None] * 3,
        "acl_manual_flag": [1, 0, 1],
        "joe_score": [None] * 3,
    })
    metrics = compute_metrics_for_prompt("SimpleFlagV1", scores)
    row = compute_pooled_metrics_for_row(scores, "SimpleFlagV1", "Basic", "Flag", "flag")
    for key, expected in {"tp": 1, "tn": 1, "fp": 0, "fn": 0}.items():
        assert metrics[f"pooled_{key}"] == row[key] == expected
