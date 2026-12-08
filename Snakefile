# Snakefile for Collusion LLM project
# This workflow manages the data processing pipeline

import os
from snakemake.exceptions import WorkflowError
from dotenv import dotenv_values

ENV_PATH = os.path.join(workflow.basedir, ".env")
ENV_EXAMPLE_PATH = os.path.join(workflow.basedir, ".env.example")

if not os.path.exists(ENV_PATH):
    raise WorkflowError(
        "Missing .env in the repository root. Copy .env.example to .env and set at least ROOT to the absolute path of this repository."
    )

env_values = dotenv_values(ENV_PATH)
root = env_values.get("ROOT")

if not root:
    raise WorkflowError(
        "Missing ROOT in .env. Set ROOT to the absolute path of this repository, for example by copying values from .env.example and updating ROOT."
    )

root = os.path.abspath(os.path.expanduser(root))
workflow_basedir = os.path.abspath(workflow.basedir)

if root != workflow_basedir:
    raise WorkflowError(
        f"ROOT in .env points to '{root}', but this Snakefile is in '{workflow_basedir}'. Update .env so ROOT matches the repository root."
    )

PYTHON_CMD = 'PYTHONPATH="{workflow.basedir}:${{PYTHONPATH:-}}" python'

INTERNAL_SCORE_BUCKET_HISTOGRAM_DIR = (
    "data/outputs/internal/mean_score_histograms_by_initial_bucket"
)
INTERNAL_SCORE_BUCKET_HISTOGRAM_OUTPUTS = [
    f"{INTERNAL_SCORE_BUCKET_HISTOGRAM_DIR}/mean_score_initial_{lower}_{lower + 5}_{aspect}.{extension}"
    for lower in range(50, 85, 5)
    for aspect in ["1x1", "16x9"]
    for extension in ["png", "pdf"]
] + [
    f"{INTERNAL_SCORE_BUCKET_HISTOGRAM_DIR}/mean_score_histograms_all_initial_buckets_portrait.png",
    f"{INTERNAL_SCORE_BUCKET_HISTOGRAM_DIR}/mean_score_histograms_all_initial_buckets_portrait.pdf",
    f"{INTERNAL_SCORE_BUCKET_HISTOGRAM_DIR}/mean_score_histograms_by_initial_bucket.txt",
]

SCATTER_SCORE_EXTENSIONS = ("_1x1.png", "_1x1.pdf", "_16x9.png", "_16x9.pdf", ".txt")
FLAGGED_SCORE_SCATTER = multiext(
    "data/outputs/figures/scatter_scores_original_vs_mean_flagged",
    *SCATTER_SCORE_EXTENSIONS,
)
EXPANDED_SCORE_SCATTER = multiext(
    "data/outputs/figures/scatter_scores_original_vs_mean",
    *SCATTER_SCORE_EXTENSIONS,
)

rule all:
    input:
        "data/datasets/queries.sqlite",
        "data/datasets/transcript_detail.feather",
        "data/datasets/human_ratings.csv",
        "data/intermediaries/companies_transcripts.csv",
        "data/raw/compustat/compustat_us.feather",
        "data/raw/compustat/compustat_global.feather",
        "data/intermediaries/gvkey_table.feather",
        "data/intermediaries/gvkey_list.txt",
        "data/datasets/company_year_compustat.feather",
        "data/intermediaries/gics_classifications.feather",
        "data/intermediaries/naics_classifications.feather",
        "data/intermediaries/sic_classifications.feather",
        "data/datasets/main_analysis_dataset.feather",
        "data/datasets/top_transcripts_data.csv",
        "data/outputs/top_transcript_data_for_joe.csv",
        "data/yaml/summary_stats.yaml",
        "data/yaml/correlates_collusive_communication.yaml",
        "data/yaml/benchmarking.yaml",
        "data/yaml/audit.yaml",
        "data/yaml/false_negative_rate.yaml",
        "data/outputs/tables/false_negative_rate_estimates.csv",
        "data/outputs/tables/false_negative_rate_estimates.tex",
        "data/outputs/tables/false_negative_rate_estimates.txt",
        "data/datasets/ask_airline_year.csv",
        "data/outputs/figures/ask_by_airline_2011_2016_16x9.pdf",
        "data/outputs/tables/detailed_industry_results.csv",
        # LLM flag outputs
        "data/outputs/tables/market_value_deciles_llm.csv",
        "data/outputs/tables/segment_tag_rates_llm.csv", 
        "data/outputs/tables/year_tag_rates_llm.csv",
        "data/outputs/figures/market_value_deciles_llm_1x1.png",
        "data/outputs/figures/segment_tag_rates_llm.png",
        "data/outputs/figures/year_tag_rates_llm_1x1.png",
        # LLM validation flag outputs (market value and year only, no sectors)
        "data/outputs/tables/market_value_deciles_llm_validation.csv",
        "data/outputs/tables/year_tag_rates_llm_validation.csv",
        "data/outputs/figures/market_value_deciles_llm_validation_1x1.png",
        "data/outputs/figures/year_tag_rates_llm_validation_1x1.png",
        # Human audit flag outputs (market value and year only, no sectors)
        "data/outputs/tables/market_value_deciles_human_audit.csv",
        "data/outputs/tables/year_tag_rates_human_audit.csv",
        "data/outputs/figures/market_value_deciles_human_audit_1x1.png",
        "data/outputs/figures/year_tag_rates_human_audit_1x1.png",
        # Benchmarking outputs
        "data/outputs/tables/benchmarking_combined.csv",
        "data/outputs/tables/prompt_benchmark_first_run.tex",
        "data/outputs/tables/prompt_benchmark_avg11.tex",
        "data/outputs/tables/model_benchmark_first_run.tex",
        "data/outputs/tables/summary_stats_dataset.csv",
        "data/outputs/tables/summary_stats_results.csv",
        # Score distribution figures
        "data/outputs/figures/original_score_entire_sample_16x9.pdf",
        "data/outputs/figures/mean_score_validated_samples_16x9.pdf",
        FLAGGED_SCORE_SCATTER,
        EXPANDED_SCORE_SCATTER,
        f"{INTERNAL_SCORE_BUCKET_HISTOGRAM_DIR}/mean_score_histograms_all_initial_buckets_portrait.pdf",
        "data/outputs/tables/projected_full_sample_llm_validation.csv",
        "data/constants/.populated"

rule download_replication_data:
    """
    Download public replication inputs from Google Drive.
    Includes the queries database, human ratings, and ANAC raw files.
    """
    output:
        "data/datasets/queries.sqlite",
        "data/raw/human_ratings/joe_scores.csv",
        "data/raw/human_ratings/acl_scores.csv",
        expand("data/raw/anac/{year}.csv", year=range(2011, 2017))
    shell:
        "bash ./src/pre_query/data_preparation/download_replication_data.sh"

rule download_transcript_detail:
    """
    Download WRDS transcript detail and deduplicate transcript versions.
    When the queries DB exists, prefer transcript IDs present in that DB.
    """
    input:
        "data/datasets/queries.sqlite"
    output:
        "data/datasets/transcript_detail.feather"
    resources:
        wrds=1
    shell:
        f"{PYTHON_CMD} src/pre_query/data_preparation/download_capiq_details.py"

rule format_human_ratings:
    """
    Build combined human_ratings.csv from Joe and ACL ratings after transcript_detail exists.
    """
    input:
        transcript_detail="data/datasets/transcript_detail.feather",
        joe_scores="data/raw/human_ratings/joe_scores.csv",
        acl_scores="data/raw/human_ratings/acl_scores.csv"
    output:
        "data/datasets/human_ratings.csv"
    shell:
        f"{PYTHON_CMD} src/pre_query/data_preparation/format_human_ratings.py"

rule export_companies_transcripts:
    """
    Export company-transcript mapping used by batch-query tooling.
    """
    input:
        transcript_detail="data/datasets/transcript_detail.feather"
    output:
        "data/intermediaries/companies_transcripts.csv"
    shell:
        f"{PYTHON_CMD} src/pre_query/data_preparation/export_companies.py"

rule case_airlines_capacities_dataset:
    """
    Build airline-year ASK dataset for the airline case study.
    """
    input:
        expand("data/raw/anac/{year}.csv", year=range(2011, 2017))
    output:
        "data/datasets/ask_airline_year.csv"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/case_airlines_capacities_dataset.py"

rule case_airlines_transcript_stats:
    """Generate case-study transcript counts and annual breakdowns."""
    input:
        "data/datasets/main_analysis_dataset.feather"
    output:
        "data/yaml/case_airlines_transcript_stats.yaml"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/case_airlines_transcript_stats.py"

rule case_airlines_capacities_figure:
    """
    Build airline ASK case-study figures and description note.
    """
    input:
        "data/datasets/ask_airline_year.csv"
    output:
        fig_1x1_png="data/outputs/figures/ask_by_airline_2011_2016_1x1.png",
        fig_1x1_pdf="data/outputs/figures/ask_by_airline_2011_2016_1x1.pdf",
        fig_16x9_png="data/outputs/figures/ask_by_airline_2011_2016_16x9.png",
        fig_16x9_pdf="data/outputs/figures/ask_by_airline_2011_2016_16x9.pdf",
        txt="data/outputs/figures/ask_by_airline_2011_2016.txt"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/case_airlines_capacities_analysis.py"

rule download_compustat_us:
    """
    Download US Compustat data from WRDS database.
    Creates feather file with US company financial data.
    """
    input:
        "data/intermediaries/gvkey_list.txt"
    output:
        "data/raw/compustat/compustat_us.feather"
    resources:
        wrds=1
    shell:
        f"{PYTHON_CMD} src/pre_query/compustat/download_compustat_us.py"

rule download_compustat_global:
    """
    Download Global Compustat data from WRDS database.
    Creates feather file with global company financial data.
    """
    input:
        "data/intermediaries/gvkey_list.txt"
    output:
        "data/raw/compustat/compustat_global.feather"
    resources:
        wrds=1
    shell:
        f"{PYTHON_CMD} src/pre_query/compustat/download_compustat_global.py"

rule get_gvkey:
    """
    Get gvkeys for company IDs from transcript_detail.feather using WRDS database.
    Creates mapping table and list of gvkeys for further processing.
    """
    input:
        "data/datasets/transcript_detail.feather"
    output:
        table="data/intermediaries/gvkey_table.feather",
        list_file="data/intermediaries/gvkey_list.txt"
    resources:
        wrds=1
    shell:
        f"{PYTHON_CMD} src/pre_query/compustat/get_gvkey.py"

rule company_year_dataset:
    """
    Create combined company-year dataset from US and Global Compustat data.
    Merges both datasets, adds location info, and maps gvkeys to company IDs.
    """
    input:
        us_feather="data/raw/compustat/compustat_us.feather",
        global_feather="data/raw/compustat/compustat_global.feather",
        gvkey_table="data/intermediaries/gvkey_table.feather"
    output:
        "data/datasets/company_year_compustat.feather"
    shell:
        f"{PYTHON_CMD} src/pre_query/compustat/company_year_dataset.py"

rule download_industry_classifications:
    """
    Download industry classification titles from WRDS database.
    Downloads complete mappings of GICS, NAICS, and SIC codes to their descriptive titles.
    Creates feather files for each classification system in data/intermediaries/.
    """
    output:
        gics="data/intermediaries/gics_classifications.feather",
        naics="data/intermediaries/naics_classifications.feather",
        sic="data/intermediaries/sic_classifications.feather"
    resources:
        wrds=1
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/download_industry_classifications.py"

rule create_top_transcripts:
    """
    Extract top transcript list from queries database.
    Queries SimpleCapacityV8.1.1 prompts, keeps earliest query per transcript,
    filters by LLM_SCORE_THRESHOLD, and saves transcriptids to CSV.
    Also saves original_score.csv with scores for all transcripts.
    """
    input:
        "data/datasets/queries.sqlite"
    output:
        top_transcripts="data/intermediaries/top_transcripts.csv",
        original_score="data/intermediaries/original_score.csv"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/top_transcript_list.py"

rule main_dataset:
    """
    Create the main analysis dataset at the transcript level.
    Combines transcript details, human ratings, LLM flags, and Compustat data.
    Creates binary flags for human and LLM collusion detection and for whether it is in human benchmark sample.
    Includes original_score from the initial LLM run for all transcripts.
    """
    input:
        transcript_detail="data/datasets/transcript_detail.feather",
        compustat="data/datasets/company_year_compustat.feather",
        human_ratings="data/datasets/human_ratings.csv",
        top_transcripts_data="data/datasets/top_transcripts_data.csv",
        original_score="data/intermediaries/original_score.csv",
        queries_db="data/datasets/queries.sqlite"
    output:
        "data/datasets/main_analysis_dataset.feather"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/main_dataset.py"

rule top_transcript_data:
    """
    Create top_transcript_data_for_joe.csv with aggregated query data and follow-up analysis.
    Also creates top_transcripts_data.csv core dataset with essential score variables only.
    Aggregates SimpleCapacityV8.1.1 prompt results by transcriptid with follow-up scores.
    Includes company names, dates, and excerpt data for detailed analysis in full version.
    """
    input:
        top_transcripts="data/intermediaries/top_transcripts.csv",
        queries_db="data/datasets/queries.sqlite",
        transcript_detail="data/datasets/transcript_detail.feather"
    output:
        full="data/outputs/top_transcript_data_for_joe.csv",
        core="data/datasets/top_transcripts_data.csv"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/top_transcript_data.py"

rule summary_stats:
    """
    Generate comprehensive summary statistics for the main analysis dataset.
    Creates organized YAML statistics covering dataset overview,
    temporal coverage, audio characteristics, company characteristics, and tagging performance.
    """
    input:
        "data/datasets/main_analysis_dataset.feather"
    output:
        yaml="data/yaml/summary_stats.yaml"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/summary_stats.py"

rule detailed_industry_results:
    """
    Generate detailed industry-level breakdown of LLM flagging results.
    Creates comprehensive breakdown by GICS, NAICS, and SIC at all hierarchy levels.
    Outputs CSV table with classification system, level, code, name, and flagging statistics.
    """
    input:
        dataset="data/datasets/main_analysis_dataset.feather",
        gics="data/intermediaries/gics_classifications.feather",
        naics="data/intermediaries/naics_classifications.feather",
        sic="data/intermediaries/sic_classifications.feather"
    output:
        "data/outputs/tables/detailed_industry_results.csv"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/detailed_industry_results.py"

rule correlates_segments:
    """
    Analyze LLM collusion tagging patterns by sector (GICS) and high collusion segments.
    Uses detailed_industry_results.csv to create combined tables and figures with both groups.
    Outputs CSV/LaTeX tables and PNG/PDF figures in 1:1 and 16:9 formats.
    Note: Requires detailed_industry_results and correlates_others to run first.
    """
    input:
        "data/outputs/tables/detailed_industry_results.csv",
        "data/datasets/main_analysis_dataset.feather",
        yaml="data/yaml/correlates_collusive_communication.yaml"
    output:
        # Combined LLM flag outputs for sectors and segments
        # Note: Figure uses custom format (10x9), not standard 1x1/16x9
        segment_table_llm="data/outputs/tables/segment_tag_rates_llm.csv",
        segment_fig_llm="data/outputs/figures/segment_tag_rates_llm.png",
        sic_yaml="data/yaml/high_collusion_sic.yaml"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/correlates_segments.py"

rule correlates_others:
    """
    Analyze LLM collusion tagging patterns by market value, year, and industry samples across three flag variables.
    Creates summary statistics, tables by market value/year, industry sample analyses, and score histograms.
    Outputs YAML summary stats, CSV/LaTeX tables, and PNG/PDF figures in 1:1 and 16:9 formats.
    """
    input:
        "data/datasets/main_analysis_dataset.feather"
    output:
        yaml="data/yaml/correlates_collusive_communication.yaml",
        # LLM flag outputs
        mv_table_llm="data/outputs/tables/market_value_deciles_llm.csv",
        year_table_llm="data/outputs/tables/year_tag_rates_llm.csv",
        mv_fig_llm="data/outputs/figures/market_value_deciles_llm_1x1.png",
        year_fig_llm="data/outputs/figures/year_tag_rates_llm_1x1.png",
        # LLM validation flag outputs
        mv_table_validation="data/outputs/tables/market_value_deciles_llm_validation.csv",
        year_table_validation="data/outputs/tables/year_tag_rates_llm_validation.csv",
        mv_fig_validation="data/outputs/figures/market_value_deciles_llm_validation_1x1.png",
        year_fig_validation="data/outputs/figures/year_tag_rates_llm_validation_1x1.png",
        # Human audit flag outputs
        mv_table_audit="data/outputs/tables/market_value_deciles_human_audit.csv",
        year_table_audit="data/outputs/tables/year_tag_rates_human_audit.csv",
        mv_fig_audit="data/outputs/figures/market_value_deciles_human_audit_1x1.png",
        year_fig_audit="data/outputs/figures/year_tag_rates_human_audit_1x1.png"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/correlates_others.py"

rule prompts_benchmark:
    """
    Generate appendix prompt-benchmarking tables against human ratings.
    """
    input:
        queries_db="data/datasets/queries.sqlite",
        human_ratings="data/datasets/human_ratings.csv"
    output:
        first_csv="data/outputs/tables/prompt_benchmark_first_run.csv",
        first_tex="data/outputs/tables/prompt_benchmark_first_run.tex",
        first_txt="data/outputs/tables/prompt_benchmark_first_run.txt",
        avg_csv="data/outputs/tables/prompt_benchmark_avg11.csv",
        avg_tex="data/outputs/tables/prompt_benchmark_avg11.tex",
        avg_txt="data/outputs/tables/prompt_benchmark_avg11.txt"
    shell:
        f"{PYTHON_CMD} src/post_query/benchmarking/prompts_benchmark.py"

rule models_benchmark:
    """
    Generate appendix model-benchmarking table against human ratings.
    """
    input:
        queries_db="data/datasets/queries.sqlite",
        human_ratings="data/datasets/human_ratings.csv",
        llm_config="assets/llm_config.json"
    output:
        csv="data/outputs/tables/model_benchmark_first_run.csv",
        tex="data/outputs/tables/model_benchmark_first_run.tex",
        txt="data/outputs/tables/model_benchmark_first_run.txt"
    shell:
        f"{PYTHON_CMD} src/post_query/benchmarking/models_benchmark.py"

rule benchmarking_analysis:
    """
    Evaluate LLM performance on human-rated benchmark datasets.
    Compares different approaches (single query, repeated queries, follow-up validation)
    and different models on Joe's ratings, ACL's ratings, and human audit data.
    Outputs combined table with two panels and YAML statistics.
    """
    input:
        "data/datasets/queries.sqlite",
        "data/datasets/human_ratings.csv",
        "assets/human_audit_final.xlsx"
    output:
        combined_csv="data/outputs/tables/benchmarking_combined.csv",
        combined_tex="data/outputs/tables/benchmarking_combined.tex",
        approach_csv="data/outputs/tables/approach_comparison.csv",
        audit_csv="data/outputs/tables/human_audit_validation.csv",
        yaml="data/yaml/benchmarking.yaml"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/benchmarking_analysis.py"

rule audit_analysis:
    """
    Generate human audit summary statistics and audit-specific YAML constants.
    """
    input:
        dataset="data/datasets/main_analysis_dataset.feather",
        repeat_scores="data/datasets/top_transcripts_data.csv",
        audit_file="assets/human_audit_final.xlsx"
    output:
        yaml="data/yaml/audit.yaml"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/audit_analysis.py"

rule false_negative_rate_analysis:
    """
    Estimate stratum-level and aggregate false-negative rates from the expert audit.
    """
    input:
        sample="assets/false_negative_audit_sample.csv",
        results="assets/false_negative_audit_results.csv",
        dataset="data/datasets/main_analysis_dataset.feather"
    output:
        csv="data/outputs/tables/false_negative_rate_estimates.csv",
        tex="data/outputs/tables/false_negative_rate_estimates.tex",
        txt="data/outputs/tables/false_negative_rate_estimates.txt",
        yaml="data/yaml/false_negative_rate.yaml"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/false_negative_rate_analysis.py"

rule audit_content_categories:
    """Validate the manual Appendix C labels and generate manuscript constants."""
    input:
        "assets/audit_content_categories.csv",
        "assets/human_audit_final.xlsx"
    output:
        "data/yaml/audit_content_categories.yaml"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/audit_content_categories.py"

rule summary_stats_dataset:
    """
    Generate publication-ready summary statistics table for dataset characteristics.
    Reports mean, median, min, max, N for continuous variables (market value, employees, audio length, transcript year).
    Outputs CSV, LaTeX, and description files for manuscript use.
    """
    input:
        "data/datasets/main_analysis_dataset.feather"
    output:
        csv="data/outputs/tables/summary_stats_dataset.csv",
        tex="data/outputs/tables/summary_stats_dataset.tex",
        txt="data/outputs/tables/summary_stats_dataset.txt"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/summary_stats_dataset.py"

rule summary_stats_results:
    """
    Generate publication-ready summary statistics table for classification results.
    Reports N, count=TRUE, percent=TRUE for boolean classification flags (LLM flags, validation flags, human audit flags, benchmark flags).
    Outputs CSV, LaTeX, and description files for manuscript use.
    """
    input:
        "data/datasets/main_analysis_dataset.feather"
    output:
        csv="data/outputs/tables/summary_stats_results.csv",
        tex="data/outputs/tables/summary_stats_results.tex",
        txt="data/outputs/tables/summary_stats_results.txt"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/summary_stats_results.py"

rule score_histogram_figures:
    """
    Generate histogram figures for LLM score distributions.
    Creates histograms of original scores for entire sample and mean scores for validated samples.
    Outputs both 1x1 and 16x9 formats in PNG and PDF.
    """
    input:
        "data/datasets/main_analysis_dataset.feather",
        "data/datasets/top_transcripts_data.csv"
    output:
        original_16x9="data/outputs/figures/original_score_entire_sample_16x9.pdf",
        mean_16x9="data/outputs/figures/mean_score_validated_samples_16x9.pdf"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/fig_scores_histogram.py"

rule scatter_scores_flagged_figure:
    """Generate Figure 4 using the original LLM-flagged validation sample."""
    input:
        "data/datasets/main_analysis_dataset.feather",
        "data/datasets/top_transcripts_data.csv"
    output:
        FLAGGED_SCORE_SCATTER
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/fig_scatter_scores_flagged.py"

rule scatter_scores_figure:
    """
    Generate the expanded scatter for the false-negative analysis.
    Combines the original flagged sample with the below-threshold repetition sample.
    """
    input:
        "data/datasets/top_transcripts_data.csv",
        "data/intermediaries/score_bin_repeat_sample.csv",
        "data/datasets/queries.sqlite"
    output:
        EXPANDED_SCORE_SCATTER
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/fig_scatter_scores.py"

rule internal_score_bucket_histograms:
    """
    Generate internal histograms of eleven-query mean scores conditional on
    five-point initial-score buckets from [50, 55) through [80, 85).
    """
    input:
        "data/intermediaries/score_bin_repeat_sample.csv",
        "data/datasets/top_transcripts_data.csv",
        "data/datasets/queries.sqlite"
    output:
        INTERNAL_SCORE_BUCKET_HISTOGRAM_OUTPUTS
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/internal/fig_mean_score_histograms_by_initial_bucket.py"

rule projected_full_sample_llm_validation:
    """
    Estimate eleven-query validation probabilities by original-score bucket and
    project the number of validated transcripts in the full sample.
    """
    input:
        "data/intermediaries/original_score.csv",
        "data/intermediaries/score_bin_repeat_sample.csv",
        "data/datasets/top_transcripts_data.csv",
        "data/datasets/queries.sqlite"
    output:
        csv="data/outputs/tables/projected_full_sample_llm_validation.csv",
        yaml="data/yaml/projected_full_sample_llm_validation.yaml"
    shell:
        f"{PYTHON_CMD} src/post_query/analysis/project_full_sample_validation.py"

rule quoted_excerpt_labels:
    """
    Generate labels for quoted excerpts in audit manuscript sections.
    Creates company/event/date labels keyed by query_id in YAML format for \\data{} usage.
    """
    input:
        queries_db="data/datasets/queries.sqlite",
        transcript_detail="data/datasets/transcript_detail.feather",
        audit_types_tex="manuscript/audit_types.tex",
        audit_errors_tex="manuscript/audit_errors.tex"
    output:
        "data/yaml/quoted_excerpt_labels.yaml"
    shell:
        f"{PYTHON_CMD} src/post_query/exports/quoted_excerpt_labels.py"

rule populate_constants:
    """
    Convert YAML statistics files to LaTeX-friendly constant files.
    Creates multiple format versions (int, float, percentage, etc.) for use in manuscripts.
    """
    input:
        "data/yaml/summary_stats.yaml",
        "data/yaml/correlates_collusive_communication.yaml",
        "data/yaml/high_collusion_sic.yaml",
        "data/yaml/benchmarking.yaml",
        "data/yaml/audit.yaml",
        "data/yaml/audit_content_categories.yaml",
        "data/yaml/case_airlines_transcript_stats.yaml",
        "data/yaml/false_negative_rate.yaml",
        "data/yaml/quoted_excerpt_labels.yaml",
        "data/yaml/projected_full_sample_llm_validation.yaml",
        "data/outputs/tables/segment_tag_rates_llm.csv"
    output:
        "data/constants/.populated"
    shell:
        f"{PYTHON_CMD} src/post_query/exports/populate_constants.py && touch data/constants/.populated"
