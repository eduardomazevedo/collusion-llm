"""Export Appendix C's manually coded true discoveries and their counts."""

#%%
import os
from pathlib import Path

import pandas as pd
import yaml

import config

CATEGORIES = range(1, 7)
MISCELLANEOUS = 6
labels_path = Path(os.path.join(config.ROOT, "assets", "audit_content_categories.csv"))
output_path = Path(os.path.join(config.DATA_DIR, "yaml", "audit_content_categories.yaml"))

print(f"Reading content categories from {labels_path}")
labels = pd.read_csv(labels_path, dtype={"query_id": int, "category": int}, keep_default_na=False)
if labels.empty:
    raise ValueError("The audit content categories are empty")
audit = pd.read_excel(config.HUMAN_AUDIT_PATH, usecols=["query_id", "T/F/N"])
true_discoveries = set(
    audit.loc[audit["T/F/N"].astype("string").str.strip().str.upper().eq("T"), "query_id"]
)
if labels["query_id"].duplicated().any():
    raise ValueError("Each audited query must have exactly one content category")
if not labels["category"].isin(CATEGORIES).all():
    raise ValueError("The content categories must be numbered 1 through 6")
if not labels.loc[labels["category"].eq(MISCELLANEOUS), "description"].str.strip().ne("").all():
    raise ValueError("Each miscellaneous entry must have a description")
missing = true_discoveries - set(labels["query_id"])
extra = set(labels["query_id"]) - true_discoveries
if missing or extra:
    raise ValueError(
        f"Content categories differ from the audit: {len(missing)} missing and {len(extra)} extra queries"
    )

stats = {
    "main_categories_pct": float(labels["category"].ne(MISCELLANEOUS).mean() * 100),
}
for category in CATEGORIES:
    group = labels.loc[labels["category"].eq(category)]
    category_stats = {
        "count": len(group),
        "percentage": len(group) / len(labels) * 100,
    }
    if category == MISCELLANEOUS:
        entries = [
            f"{description} [{', '.join(rows['query_id'].astype(str))}]"
            for description, rows in group.groupby("description", sort=False)
        ]
        category_stats["entries"] = " \\\\\n".join(entries)
    else:
        category_stats["query_ids"] = ", ".join(group["query_id"].astype(str))
    stats[f"category_{category}"] = category_stats
    print(f"  Category {category}: {len(group):,} transcripts")

output_path.parent.mkdir(parents=True, exist_ok=True)
with output_path.open("w", encoding="utf-8") as handle:
    yaml.safe_dump(stats, handle, sort_keys=False)
print(f"Saved content category statistics to {output_path}")
