"""Generate the case study's airline-level transcript counts from Capital IQ."""

#%%
import os
from pathlib import Path

import pandas as pd
import yaml

import config

AIRLINES = {"gol": 10127886, "latam": 371065}
CASE_START_YEAR = 2012
CASE_END_YEAR = 2016
analysis_path = os.path.join(config.DATA_DIR, "datasets", "main_analysis_dataset.feather")
output_path = Path(os.path.join(config.DATA_DIR, "yaml", "case_airlines_transcript_stats.yaml"))

print(f"Loading airline transcript flags from {analysis_path}")
transcripts = pd.read_feather(
    analysis_path,
    columns=["companyid", "mostimportantdateutc", "llm_flag", "llm_validation_flag"],
)
transcripts = transcripts.loc[transcripts["companyid"].isin(AIRLINES.values())].copy()
transcripts["year"] = pd.to_datetime(transcripts["mostimportantdateutc"]).dt.year
if transcripts["year"].isna().any():
    raise ValueError("Some case-study airline transcripts have no event year")

stats = {}
for airline, company_id in AIRLINES.items():
    company = transcripts.loc[transcripts["companyid"].eq(company_id)]
    airline_stats = {}
    for stage, column in {"flagged": "llm_flag", "validated": "llm_validation_flag"}.items():
        years = company.loc[company[column].eq(True).fillna(False), "year"]
        by_year = years.value_counts().sort_index()
        airline_stats[stage] = {
            "total": len(years),
            "case_period_count": int(years.between(CASE_START_YEAR, CASE_END_YEAR).sum()),
            "count_in_2022_2023": int(years.between(2022, 2023).sum()),
            "by_year": ", ".join(f"{int(year)} ({count})" for year, count in by_year.items()) or "none",
        }
        print(f"  {airline.upper()} {stage}: {len(years):,} transcripts")
    stats[airline] = airline_stats

output_path.parent.mkdir(parents=True, exist_ok=True)
with output_path.open("w", encoding="utf-8") as handle:
    yaml.safe_dump(stats, handle, sort_keys=False)
print(f"Saved airline transcript statistics to {output_path}")
