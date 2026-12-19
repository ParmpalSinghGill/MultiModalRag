# Cloud N-Questions Runner (`cloud_eval`)

Run **N** benchmark questions against the deployed AWS MultiFormat RAG platform (after `./infra/bin/03_resume.sh` or `./infra/bin/01_initial_deploy.sh`) and save all results to a JSON file.

## What It Does

1. **Reads AWS config automatically** from `infra/terraform/foundation` outputs (`documents_bucket`, `region`, `http_api_endpoint`).
2. **Checks S3 first (no duplicate uploads):** For each document needed by the `N` questions, checks `s3://<documents_bucket>/raw/<doc_id>/<filename>` using `head_object`.
   * If already in S3 → skips upload.
   * If missing → uploads the local file to S3.
3. **Waits for ingestion** via `GET /jobs/{doc_id}` until each document is `COMPLETED`.
4. **Runs `N` questions** via IAM SigV4-signed `POST /query` requests.
5. **Saves output to a file** (`cloud_eval/results_<N>_questions.json` by default).

## Prerequisites

* Cloud platform is running (`./infra/bin/03_resume.sh`).
* AWS credentials configured (`aws sts get-caller-identity` works).
* Python environment with `boto3` installed (e.g., `conda activate ERAG`).

## Quick Start

```bash
# Run the first 3 questions and save to cloud_eval/results_3_questions.json
python cloud_eval/run_n_questions.py -n 3

# Run all 5 questions from the default benchmark file
python cloud_eval/run_n_questions.py -n 5

# Custom output file and Bedrock model
python cloud_eval/run_n_questions.py -n 2 -o cloud_eval/my_run.json --model-id amazon.nova-micro-v1:0
```

## CLI Options

| Flag | Default | Description |
|---|---|---|
| `-n`, `--num-questions` | `5` | Number of questions to run (`0` = all questions in the file) |
| `--questions-file` | `data/finance/metadata/selected_questions_5.json` | Input questions JSON file |
| `-o`, `--output` | `cloud_eval/results_<N>_questions.json` | Output JSON report path |
| `--top-k` | `4` | Number of retrieved chunks per question |
| `--search-mode` | `hybrid` | Retrieval mode: `hybrid`, `knn`, or `bm25` |
| `--model-id` | Server default | Optional Bedrock model ID override |
| `--bypass-cache` | `false` | Bypass Redis query cache |
| `--no-wait` | `false` | Skip polling `GET /jobs/{doc_id}` before querying |
| `--wait-timeout` | `600` | Max seconds to wait for document ingestion |
| `--bucket`, `--region`, `--api-url` | Terraform outputs | Manual overrides if not using local Terraform state |
