# MultiFormatRag — Session Handoff Status

**Last updated:** 2026-12-19  
**Environment:** `mfrag-prod` (`ap-southeast-2`, AWS account `177036897291`)  
**Index:** `multimodal_rag_finance_titan512` (`amazon.titan-embed-text-v2:0`)

---

## 1. Completed in This Session
1. **Local disk cleanup:** Reclaimed ~45+ GB on `/` (Docker build cache, unused Docker images, stopped containers, `pip`/`uv`/`npm`/`conda` caches).
2. **CloudWatch Dashboard deployed:**
   - Added `aws_cloudwatch_dashboard.main` (`mfrag-prod-overview`) in `infra/terraform/foundation/monitoring.tf` and `cloudwatch_dashboard_url` in `infra/terraform/foundation/outputs.tf`.
   - Applied via `terraform -chdir=infra/terraform/foundation apply`.
   - URL: `https://ap-southeast-2.console.aws.amazon.com/cloudwatch/home?region=ap-southeast-2#dashboards:name=mfrag-prod-overview`
3. **Root-caused `ParseDocument` failures (12 `FAILED` docs in DynamoDB / DLQ):**
   - `rapidocr` in the worker container calls `torch.load(..., weights_only=True)` on legacy `.pth` OCR checkpoints, which raises `pickle.UnpicklingError` on PyTorch ≥ 2.6.
   - Added `_enable_legacy_rapidocr_torch_load()` in `services/worker.py` and verified locally in Docker against `data_ingestion/raw_documents/3152577/3152577.pdf` (`108` chunks, `20` figures).
4. **Paused AWS platform for the night:**
   - `infra/bin/02_pause.sh --yes --drain-timeout 1 --requeue-on-timeout` was run so active/waiting jobs are requeued to SQS, OpenSearch is snapshotted to S3, and hourly-billed runtime resources are torn down.

---

## 2. Exact Next Steps to Resume (in Any New Chat)
1. **Deploy the `services/worker.py` RapidOCR fix & resume the platform:**
   - `infra/terraform/foundation/terraform.tfvars` currently has `image_tag = "2026-12-19-titan512"`.
   - ECR tags are immutable (`2026-12-19-titan512`, `2026-12-19-titan512-v2`, and `2026-12-19-ocrfix-v3` were already touched). Use a fresh tag such as `2026-12-19-ocrfix-v4`:
     ```bash
     ./infra/bin/03_resume.sh --update-code 2026-12-19-ocrfix-v4
     ```
2. **Re-run the 12 `FAILED` documents (and clear the DLQ):**
   - `ragctl start`'s `reconcile_documents()` re-queues `None`, `PROCESSING`, and (on fresh index) `COMPLETED` docs, **not** `FAILED` docs.
   - After resuming with `2026-12-19-ocrfix-v4`, reset or re-queue the `FAILED` items in DynamoDB (`mfrag-prod-documents`) with `force=True` into `mfrag-prod-ingest` SQS and purge `mfrag-prod-ingest-dlq`.
3. **Note on AWS CLI / `ragctl` credentials:**
   - `ragctl` directly may fail with `botocore[crt]` missing if `AWS_CONFIG_FILE` isn't set. Use `infra/bin/02_pause.sh` / `infra/bin/03_resume.sh` (which wrap `aws configure export-credentials --format process`).
