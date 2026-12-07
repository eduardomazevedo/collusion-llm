"""Recreate the submission scatter plot using the original LLM-flagged sample.

Plot original scores against eleven-query means, grouped by validation status.
"""

#%%
import os
from pathlib import Path

import matplotlib.pyplot as plt
import numpy as np
import pandas as pd

import config
from modules.colors import (
    GHIBLI_COLORS,
    PAPER_FONT_SIZES,
    PAPER_WIDE_FIGURE_SIZE,
    STYLE_CONFIG,
    apply_ghibli_theme,
)

#%%
OUT_DIR = Path(os.path.join(config.DATA_DIR, "outputs", "figures"))
OUT_DIR.mkdir(parents=True, exist_ok=True)
OUTPUT_STEM = "scatter_scores_original_vs_mean_flagged"

apply_ghibli_theme()

print("Loading the original LLM-flagged validation sample...")
transcripts = pd.read_feather(
    os.path.join(config.DATA_DIR, "datasets", "main_analysis_dataset.feather"),
    columns=[
        "transcriptid",
        "original_score",
        "llm_flag",
        "llm_validation_flag",
        "human_audit_flag",
    ],
)
repeated_scores = pd.read_csv(
    os.path.join(config.DATA_DIR, "datasets", "top_transcripts_data.csv"),
    usecols=["transcriptid", "mean_score_ten_repeats"],
)
flagged = transcripts.loc[transcripts["llm_flag"].eq(True)].merge(
    repeated_scores,
    on="transcriptid",
    validate="one_to_one",
).dropna(subset=["original_score", "mean_score_ten_repeats"])

# Assign each point to the most selective group it belongs to.
flagged["group"] = "LLM Flagged Only"
flagged.loc[flagged["llm_validation_flag"].eq(True), "group"] = "LLM Validated"
flagged.loc[flagged["human_audit_flag"].eq(True), "group"] = "Audit Validated"
group_colors = {
    "LLM Flagged Only": GHIBLI_COLORS[0],
    "LLM Validated": GHIBLI_COLORS[1],
    "Audit Validated": GHIBLI_COLORS[2],
}
print(f"Plotting {len(flagged):,} transcripts with eleven-query mean scores")
for group in group_colors:
    print(f"  {group}: {flagged['group'].eq(group).sum():,}")

#%%
coefficients = np.polyfit(flagged["original_score"], flagged["mean_score_ten_repeats"], 1)
fit_x = np.linspace(70, 100, 100)
fit_y = np.polyval(coefficients, fit_x)

for aspect_ratio, figsize in [("1x1", (8, 8)), ("16x9", PAPER_WIDE_FIGURE_SIZE)]:
    if aspect_ratio == "16x9":
        plt.rcParams.update(PAPER_FONT_SIZES)
    fig, ax = plt.subplots(figsize=figsize)

    for group, color in group_colors.items():
        points = flagged.loc[flagged["group"].eq(group)]
        if points.empty:
            continue
        # Reset the historical seed for each group to reproduce the submission.
        jitter = np.random.RandomState(42).uniform(-0.5, 0.5, size=len(points))
        ax.scatter(
            points["original_score"] + jitter,
            points["mean_score_ten_repeats"],
            color=color,
            label=f"{group} (N={len(points):,})",
            alpha=0.3,
            s=12 if aspect_ratio == "16x9" else None,
        )

    ax.plot(
        [0, 100], [0, 100],
        color=STYLE_CONFIG["line_color"], linestyle="--",
    )
    ax.plot(fit_x, fit_y, color=STYLE_CONFIG["line_color"])
    ax.set_xlabel("Original LLM Score")
    ax.set_ylabel("Mean LLM Score (11 Queries)")
    ax.set_xlim(70, 100)
    ax.set_ylim(0, 100)
    ax.legend(loc="lower right")
    fig.tight_layout()

    for extension in ["png", "pdf"]:
        output_path = OUT_DIR / f"{OUTPUT_STEM}_{aspect_ratio}.{extension}"
        fig.savefig(output_path, dpi=300)
        print(f"Saved: {output_path}")
    plt.close(fig)

note_path = OUT_DIR / f"{OUTPUT_STEM}.txt"
note_path.write_text(
    "Scatter plot of original LLM scores against eleven-query means for the "
    "original LLM-flagged validation sample. Points are grouped by validation "
    "status and horizontally jittered. The plot includes a linear fit and a "
    "45-degree line. Produced by "
    "src/post_query/analysis/fig_scatter_scores_flagged.py.\n",
    encoding="utf-8",
)
print(f"Saved: {note_path}")
