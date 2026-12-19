# MultiFormat RAG: End-to-End Pipeline & Data Flow Guide

This guide explains **where to upload documents**, **how data moves through every AWS service**, **where each piece of data is stored**, and **how Pause (`02_pause.sh`) & Resume (`03_resume.sh`) preserve your state**.

---

## 1. Where & How to Upload Documents (After `01_initial_deploy.sh` or `03_resume.sh`)

Once the platform is running, upload files into the **documents S3 bucket** (`mfrag-prod-documents-<account-id>`) under the `raw/` prefix.

### Get your bucket & API details
```bash
DOCS_BUCKET=$(terraform -chdir=infra/terraform/foundation output -raw documents_bucket)
REGION=$(terraform -chdir=infra/terraform/foundation output -raw region)
API_URL=$(terraform -chdir=infra/terraform/foundation output -raw http_api_endpoint)
```

### Option A: Upload directly to S3 (CLI or AWS Console)
Both folder layouts are supported by [`derive_doc_id`](lambda/pipeline_tasks/handler.py):
* **`raw/<doc_id>/<filename>`** → `doc_id` is `<doc_id>` (e.g., `raw/3152577/3152577.pdf` → `doc_id = "3152577"`).
* **`raw/<filename>`** → `doc_id` is the filename without extension (e.g., `raw/report.pdf` → `doc_id = "report"`).

```bash
aws s3 cp your_document.pdf "s3://${DOCS_BUCKET}/raw/your_document.pdf" --region "${REGION}"
```

> [!NOTE]
> * **Supported extensions:** `.pdf`, `.docx`, `.pptx`, `.xlsx`, `.html`, `.png`, `.jpg`, `.jpeg`, `.tiff`
> * **Ignored prefix:** `raw/metadata/...` is skipped intentionally.

### Option B: Upload via API (`POST /documents`)
The [`create_upload`](lambda/control_api/handler.py) handler in `control_api` Lambda generates a 15-minute presigned S3 `PUT` URL targeting `raw/<doc_id>/<filename>`:
1. Send a SigV4-signed `POST ${API_URL}/documents` with JSON body `{"doc_id": "my-doc-1", "filename": "report.pdf"}`.
2. HTTP `PUT` the file to the returned `upload_url`.
*(Returns `503` if the platform is paused.)*

---

## 2. Ingestion Pipeline: Upload → Searchable Vectors

```text
S3 (raw/)
  │  ObjectCreated:* event (filtered by suffix)
  ▼
SQS Queue (mfrag-prod-ingest, 14-day retention; DLQ after 5 failures)
  │  Polled (batch_size = 1)
  ▼
EventBridge Pipe (mfrag-prod-ingest)
  │  Starts execution (FIRE_AND_FORGET)
  ▼
Step Functions (mfrag-prod-ingestion)
  ├─ 1. ParseEvent    (Lambda: pipeline_tasks)  -> extracts bucket, key, etag, doc_id
  ├─ 2. AcquireSlot   (Lambda: pipeline_tasks)  -> checks INGESTION/GATE & acquires SLOT#<0..1>
  ├─ 3. Claim         (Lambda: pipeline_tasks)  -> sets DynamoDB DOC#<doc_id>/VER#<etag> = PROCESSING
  ├─ 4. ParseDocument (ECS Fargate: parse task) -> Docling + figures -> S3 figures/ & processed/
  ├─ 5. IndexDocument (ECS Fargate: index task) -> 384-d embeddings -> OpenSearch
  ├─ 6. MarkComplete  (Lambda: pipeline_tasks)  -> sets DynamoDB status = COMPLETED
  └─ 7. ReleaseSlot   (Lambda: pipeline_tasks)  -> frees SLOT#<n> lease
```

### Detailed Step-by-Step Breakdown

1. **S3 Event Notification ([`storage.tf`](terraform/foundation/storage.tf))**
   * Every `s3:ObjectCreated:*` under `raw/` matching a supported suffix triggers an SQS message to `mfrag-prod-ingest`.
2. **EventBridge Pipe ([`compute.tf`](terraform/foundation/compute.tf))**
   * Connects SQS to Step Functions without custom polling code. When paused (`02_pause.sh`), the pipe is `STOPPED` so messages wait safely in SQS (up to 14 days).
3. **Step Functions Gate & Slot Lease ([`ingestion.asl.json.tftpl`](terraform/foundation/ingestion.asl.json.tftpl) & [`pipeline_tasks/handler.py`](lambda/pipeline_tasks/handler.py))**
   * **`ParseEvent`** ([ASL](terraform/foundation/ingestion.asl.json.tftpl) → [`parse_event`](lambda/pipeline_tasks/handler.py)): Reads the S3 record (or controller requeue payload via [`documents_from_body`](lambda/pipeline_tasks/handler.py)) and derives `doc_id`, `bucket`, `key`, and `etag`.
   * **`AcquireSlot`** ([ASL](terraform/foundation/ingestion.asl.json.tftpl) → [`acquire_slot`](lambda/pipeline_tasks/handler.py)): Checks `mfrag-prod-control` (`pk="INGESTION", sk="GATE"`) via [`ingestion_open`](lambda/pipeline_tasks/handler.py).
     * If `accepting` is `false`, returns `DEFERRED` → Step Functions pushes the message back into SQS ([`ReturnToQueue`](terraform/foundation/ingestion.asl.json.tftpl)) and exits cleanly.
     * Otherwise, acquires one of `MAX_CONCURRENT_JOBS` (`2`) lease slots (`SLOT#0`, `SLOT#1`) in `mfrag-prod-documents`. If all slots are busy, waits 60s and retries. Dead/crashed executions are automatically detected via [`execution_running`](lambda/pipeline_tasks/handler.py) and their slots can be reclaimed.
   * **`Claim`** ([ASL](terraform/foundation/ingestion.asl.json.tftpl) → [`claim`](lambda/pipeline_tasks/handler.py)): Writes `pk="DOC#<doc_id>"`, `sk="VER#<etag>"`, `status="PROCESSING"` in `mfrag-prod-documents` (with a 365-day TTL). If this exact `(doc_id, etag)` is already `COMPLETED` (and `force != true`), it skips processing.
4. **Fargate Parse Worker ([`services/worker.py`](../services/worker.py) → `run_parse`)**
   * Triggered by [`ParseDocument`](terraform/foundation/ingestion.asl.json.tftpl) on **Fargate Spot** by default.
   * First checks if `s3://<documents_bucket>/processed/<doc_id>/<etag>/chunks.json` already exists via [`processed_key`](../services/worker.py) — if so, reuses it!
   * Downloads the raw file from `s3://.../raw/...`.
   * Runs **IBM Docling** ([`DoclingProcessor`](../data_ingestion/docling_processor.py), `max_tokens=220`, `extract_figures=True`, `images_scale=2.0`, `classify_figures=True`) to extract prose chunks, structured Markdown tables, and cropped chart/figure PNGs.
   * Uploads figures to `s3://<documents_bucket>/figures/...` with SHA-256 deduplication ([`S3FigureUploader`](../data_ingestion/s3_figure_uploader.py)).
   * Strips container-local paths via [`make_portable`](../services/worker.py) and writes the final chunk JSON in a single atomic `PUT` to `s3://<documents_bucket>/processed/<doc_id>/<etag>/chunks.json`.
5. **Fargate Index Worker ([`services/worker.py`](../services/worker.py) → `run_index`)**
   * Triggered by [`IndexDocument`](terraform/foundation/ingestion.asl.json.tftpl).
   * Reads `processed/<doc_id>/<etag>/chunks.json`.
   * Encodes chunks into **384-dimensional vectors** using `all-MiniLM-L6-v2` via [`OpenSearchIndexer`](../data_ingestion/opensearch_indexer.py).
   * Indexes chunks idempotently into **OpenSearch** (index: `multimodal_rag_finance`) and removes stale chunks from any older `etag` of the same `doc_id` via [`remove_stale_chunks`](../services/worker.py).
6. **Completion & Error Handling ([`ingestion.asl.json.tftpl`](terraform/foundation/ingestion.asl.json.tftpl))**
   * On success: [`MarkComplete`](terraform/foundation/ingestion.asl.json.tftpl) calls [`finish`](lambda/pipeline_tasks/handler.py) to set `status="COMPLETED"` in DynamoDB, and [`ReleaseSlot`](terraform/foundation/ingestion.asl.json.tftpl) calls [`release_slot`](lambda/pipeline_tasks/handler.py).
   * On failure (after retries): [`MarkFailed`](terraform/foundation/ingestion.asl.json.tftpl) records the error in DynamoDB, [`SendToDlq`](terraform/foundation/ingestion.asl.json.tftpl) sends the payload + error to `mfrag-prod-ingest-dlq`, and `ReleaseSlot` frees the slot.

---

## 3. Query Pipeline: Asking Questions (`POST /query`)

```text
Client (IAM SigV4)
  │  POST /query
  ▼
API Gateway ──▶ VPC Link ──▶ Internal ALB ──▶ FastAPI on ECS Fargate (services/api.py)
                                                ├─ 1. Redis cache check (if enable_redis=true)
                                                ├─ 2. Hybrid Search (k-NN + BM25) -> OpenSearch
                                                ├─ 3. LLM Generation -> Amazon Bedrock Converse API
                                                └─ 4. Sign figure URLs (15-min S3 presigned GET)
```

* **`POST /query`** ([`query`](../services/api.py) & [`QueryRequest`](../services/api.py) in `services/api.py`):
  1. Accepts `question`, optional `doc_filter`, `top_k` (default `4`), `search_mode` (`"hybrid"`, `"knn"`, `"bm25"`), `model_id`, `temperature`, `max_tokens`, and `bypass_cache`.
  2. Builds [`MultimodalRAGPipeline`](../data_generation/rag_pipeline.py) via [`build_pipeline`](../services/api.py); checks Redis if `enable_redis = true` (when `false`, the cache fails fast and stays inactive).
  3. Runs hybrid search (384-d cosine k-NN + BM25 keyword search) against OpenSearch `multimodal_rag_finance`.
  4. Sends retrieved tables, text, and figure descriptions to **Amazon Bedrock** (`meta.llama3-8b-instruct-v1:0` by default).
  5. Converts any `s3://.../figures/...` links in `sources` into 15-minute `image_presigned_url` HTTPS links via [`add_figure_links`](../services/api.py) so clients can view charts securely from the private S3 bucket.

### Always-On Routes ([`infra/lambda/control_api/handler.py`](lambda/control_api/handler.py))
These routes run on Lambda and keep working even while paused (`02_pause.sh`):
* `GET /status` ([`platform_state`](lambda/control_api/handler.py)) → current `ragctl` operation/phase and whether ingestion is accepting jobs.
* `GET /jobs/{doc_id}` ([`get_job`](lambda/control_api/handler.py)) → ingestion status (`PROCESSING`, `COMPLETED`, `FAILED`), attempts, timestamps, and error details from DynamoDB.
* `POST /documents` ([`create_upload`](lambda/control_api/handler.py)) → returns presigned S3 upload URL (returns `503` while paused).
* `POST /query` → handled by FastAPI when running; falls back to `$default` (`503`) while paused.

---

## 4. Where Every Piece of Data Lives (And What Survives Pause)

| Store / Prefix | What It Holds | Kept During `02_pause.sh`? |
|---|---|---|
| **S3 `documents`: `raw/`** | Original uploaded PDFs/docs | **Yes** |
| **S3 `documents`: `figures/`** | SHA-256 deduplicated cropped charts/figures | **Yes** |
| **S3 `documents`: `processed/<doc_id>/<etag>/chunks.json`** | Docling parsed chunks (allows fast re-indexing without re-parsing) | **Yes** |
| **S3 `backups`: `opensearch-snapshots/`** | Verified OpenSearch index snapshots | **Yes** |
| **S3 `backups`: `infrastructure-state/latest.json`** | Checksummed manifest with snapshot UUID, doc counts, runtime config | **Yes** |
| **DynamoDB `mfrag-prod-documents`** | Per-document ingestion status (`DOC#<id>/VER#<etag>`) & slot leases | **Yes** |
| **DynamoDB `mfrag-prod-control`** | Ingestion gate (`INGESTION/GATE`), `ragctl` lock & history | **Yes** |
| **SQS `mfrag-prod-ingest` & DLQ** | Queued uploads waiting for processing (14-day retention) | **Yes** |
| **OpenSearch `multimodal_rag_finance`** | Live k-NN + BM25 search index | **Destroyed by `02_pause.sh`, restored from S3 snapshot by `03_resume.sh`** |

### What if you upload to S3 while the system is paused?
1. S3 sends the event to SQS, where it waits safely (up to 14 days) because the EventBridge Pipe is stopped.
2. When you run `./infra/bin/03_resume.sh`, `ragctl start` restores OpenSearch from your S3 snapshot ([`restore_index`](controller/ragctl/workflows.py)), runs **[`reconcile_documents`](controller/ragctl/workflows.py)** (comparing `raw/` against `mfrag-prod-documents` so even messages older than 14 days are recovered), opens the ingestion gate, and resumes the EventBridge Pipe.

---

## 5. How to Check Status & Logs

```bash
# Check overall platform, OpenSearch, queue depth, and backup health
./infra/bin/ragctl status
```

* **Ingestion workflow graph:** AWS Console → **Step Functions** → `mfrag-prod-ingestion`
* **Worker logs (Docling parse & OpenSearch index):** CloudWatch Log Group `/ecs/mfrag-prod/worker`
* **API logs (FastAPI `/query`):** CloudWatch Log Group `/ecs/mfrag-prod/api`
* **Pipeline Lambda logs:** CloudWatch Log Group `/aws/lambda/mfrag-prod-pipeline-tasks`
