"""
End-to-end 100-question evaluation for MultiFormatRag (Titan V2 512d + Nemotron Nano 30B):
1. Uploads missing PDFs from selected_questions_100.json to S3 (raw/<doc_id>/<file>).
2. Optionally re-indexes already-COMPLETED docs into the new index via Step Functions (force=true).
3. Waits for all unique documents to reach COMPLETED.
4. Queries POST /query (hybrid, top_k=5) for all 100 questions using nvidia.nemotron-nano-3-30b.
5. Computes page-level retrieval metrics: Precision@K, Recall@K, MRR, NDCG@K.
6. Runs local Ollama LLM-as-a-Judge (qwen3:8b) comparing generated answer vs ground truth.
7. Saves full results + metrics summary to cloud_eval/results_100_titan512_nemotron30b.json.
"""

import argparse
import json
import math
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Set, Tuple

import boto3
from botocore.auth import SigV4Auth
from botocore.awsrequest import AWSRequest
from botocore.exceptions import ClientError

ROOT_DIR = Path(__file__).resolve().parent.parent
DEFAULT_TF_DIR = ROOT_DIR / "infra" / "terraform" / "foundation"
DEFAULT_QUESTIONS = ROOT_DIR / "data" / "finance" / "metadata" / "selected_questions_100.json"
DEFAULT_OUTPUT = ROOT_DIR / "cloud_eval" / "results_100_titan512_nemotron30b.json"
OLLAMA_URL = "http://localhost:11434/api/chat"


def ensure_aws_config_env() -> None:
    """Use credential_process when AWS_ACCESS_KEY_ID isn't set so tokens auto-refresh."""
    if os.environ.get("AWS_ACCESS_KEY_ID") or os.environ.get("AWS_CONFIG_FILE"):
        return
    try:
        subprocess.check_call(
            ["aws", "configure", "export-credentials", "--format", "process"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        import tempfile
        tf = tempfile.NamedTemporaryFile("w", delete=False, suffix=".aws")
        tf.write(
            "[default]\n"
            "region = ap-southeast-2\n"
            "credential_process = env -u AWS_CONFIG_FILE aws configure export-credentials --format process\n"
        )
        tf.close()
        os.environ["AWS_CONFIG_FILE"] = tf.name
    except Exception:
        pass


def tf_output(tf_dir: Path, name: str) -> str:
    return subprocess.check_output(
        ["terraform", f"-chdir={tf_dir}", "output", "-raw", name],
        text=True,
    ).strip()


def sigv4_request(
    session: boto3.Session,
    region: str,
    method: str,
    url: str,
    payload: Optional[Dict[str, Any]] = None,
    timeout: int = 120,
) -> Tuple[int, Dict[str, Any]]:
    creds = session.get_credentials()
    body = json.dumps(payload).encode("utf-8") if payload is not None else b""
    headers = {"content-type": "application/json"} if payload is not None else {}
    aws_req = AWSRequest(method=method, url=url, data=body or None, headers=headers)
    SigV4Auth(creds.get_frozen_credentials(), "execute-api", region).add_auth(aws_req)
    req = urllib.request.Request(
        url=url, data=body if payload is not None else None, headers=dict(aws_req.headers), method=method
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read().decode("utf-8")
            return resp.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as exc:
        raw = exc.read().decode("utf-8", errors="replace")
        try:
            return exc.code, json.loads(raw)
        except ValueError:
            return exc.code, {"raw": raw}


def extract_gt_pages(question_item: Dict[str, Any]) -> List[int]:
    pages: Set[int] = set()
    for p in question_item.get("gt_image_paths_rel") or []:
        m = re.search(r"_page_0*(\d+)\.", str(p))
        if m:
            pages.add(int(m.group(1)))
    return sorted(pages)


def compute_retrieval_metrics(
    retrieved_sources: List[Dict[str, Any]],
    gt_doc_id: str,
    gt_pages: List[int],
    k: int,
) -> Dict[str, float]:
    """Compute page-level Precision@K, Recall@K, MRR, and NDCG@K."""
    gt_set = set(gt_pages)
    if not gt_set:
        return {"precision": 0.0, "recall": 0.0, "mrr": 0.0, "ndcg": 0.0}

    top_sources = retrieved_sources[:k]
    chunk_hits = 0
    seen_rel_pages: Set[int] = set()
    mrr = 0.0
    dcg = 0.0

    for rank, src in enumerate(top_sources, start=1):
        src_doc = str(src.get("document_id", ""))
        src_pages = [int(p) for p in (src.get("page_numbers") or []) if str(p).isdigit()]
        matched = (src_doc == str(gt_doc_id)) and any(p in gt_set for p in src_pages)
        if matched:
            chunk_hits += 1
            if mrr == 0.0:
                mrr = 1.0 / rank
            new_pages = [p for p in src_pages if p in gt_set and p not in seen_rel_pages]
            if new_pages:
                seen_rel_pages.update(new_pages)
                dcg += 1.0 / math.log2(rank + 1)

    precision = chunk_hits / k if k > 0 else 0.0
    recall = len(seen_rel_pages) / len(gt_set) if gt_set else 0.0
    ideal_hits = min(len(gt_set), k)
    idcg = sum(1.0 / math.log2(r + 1) for r in range(1, ideal_hits + 1))
    ndcg = (dcg / idcg) if idcg > 0 else 0.0

    return {
        "precision": round(precision, 4),
        "recall": round(recall, 4),
        "mrr": round(mrr, 4),
        "ndcg": round(ndcg, 4),
    }


def judge_with_ollama(question: str, ground_truth: str, generated: str, model: str = "qwen3:8b") -> Dict[str, Any]:
    """Use local Ollama model to judge whether generated answer matches ground truth."""
    prompt = (
        "You are a strict grading assistant. Compare the GENERATED ANSWER against the GROUND TRUTH ANSWER "
        "for the given QUESTION. Focus on factual and numerical correctness (minor wording differences are OK, "
        "wrong numbers or missing core facts or 'insufficient information' are INCORRECT).\n\n"
        f"QUESTION: {question}\n"
        f"GROUND TRUTH: {ground_truth}\n"
        f"GENERATED ANSWER: {generated}\n\n"
        'Respond ONLY with a single JSON object: {"correct": true or false, "reason": "short 1-sentence reason"}'
    )
    payload = {
        "model": model,
        "messages": [{"role": "user", "content": prompt}],
        "stream": False,
        "think": False,
        "options": {"temperature": 0.0, "num_predict": 120},
    }
    req = urllib.request.Request(
        OLLAMA_URL,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=90) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        content = data.get("message", {}).get("content", "").strip()
        m = re.search(r"\{.*\}", content, re.DOTALL)
        if m:
            parsed = json.loads(m.group(0))
            correct = bool(parsed.get("correct", False))
            return {"correct": correct, "score": 1 if correct else 0, "reason": str(parsed.get("reason", ""))[:300]}
        low = content.lower()
        correct = "true" in low and "false" not in low
        return {"correct": correct, "score": 1 if correct else 0, "reason": content[:300]}
    except Exception as exc:
        return {"correct": False, "score": 0, "reason": f"judge_error: {exc}"}


def ensure_s3_uploads(s3_client: Any, bucket: str, questions: List[Dict[str, Any]]) -> Tuple[List[str], List[str]]:
    seen: Dict[str, Path] = {}
    for q in questions:
        doc_id = str(q["document_id"])
        if doc_id not in seen:
            p = Path(q["local_pdf"]) if q.get("local_pdf") else ROOT_DIR / "data" / "finance" / "documents" / doc_id / f"{doc_id}.pdf"
            seen[doc_id] = p

    uploaded: List[str] = []
    skipped: List[str] = []
    for doc_id, local_path in seen.items():
        key = f"raw/{doc_id}/{local_path.name}"
        try:
            s3_client.head_object(Bucket=bucket, Key=key)
            skipped.append(doc_id)
        except ClientError as exc:
            if exc.response.get("Error", {}).get("Code") in ("404", "NoSuchKey", "NotFound"):
                print(f"[S3 UPLOAD] {local_path.name} -> s3://{bucket}/{key}")
                s3_client.upload_file(str(local_path), bucket, key)
                uploaded.append(doc_id)
            else:
                raise
    print(f"[S3 DONE] uploaded={len(uploaded)}, already_existed={len(skipped)}, total_unique_docs={len(seen)}")
    return uploaded, skipped


def wait_for_docs_via_ddb(region: str, table_name: str, doc_ids: List[str], timeout_s: int = 3600) -> Tuple[Set[str], Set[str]]:
    ddb = boto3.client("dynamodb", region_name=region)
    pending = set(doc_ids)
    completed: Set[str] = set()
    failed: Set[str] = set()
    deadline = time.time() + timeout_s

    while pending:
        for doc_id in list(pending):
            resp = ddb.query(
                TableName=table_name,
                KeyConditionExpression="pk = :pk",
                ExpressionAttributeValues={":pk": {"S": f"DOC#{doc_id}"}},
            )
            statuses = [it.get("status", {}).get("S", "") for it in resp.get("Items", [])]
            if "COMPLETED" in statuses:
                completed.add(doc_id)
                pending.discard(doc_id)
            elif statuses and all(s == "FAILED" for s in statuses):
                failed.add(doc_id)
                pending.discard(doc_id)

        print(f"[INGEST] completed={len(completed)}/{len(doc_ids)} failed={len(failed)} pending={len(pending)}", flush=True)
        if not pending or time.time() >= deadline:
            break
        time.sleep(20)
    return completed, failed


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--questions-file", default=str(DEFAULT_QUESTIONS))
    parser.add_argument("-o", "--output", default=str(DEFAULT_OUTPUT))
    parser.add_argument("--top-k", type=int, default=5)
    parser.add_argument("--model-id", default="nvidia.nemotron-nano-3-30b")
    parser.add_argument("--judge-model", default="qwen3:8b")
    parser.add_argument("--skip-ingest-wait", action="store_true")
    parser.add_argument("--wait-timeout", type=int, default=3600)
    parser.add_argument("--judge-only-from", default=None, help="Re-run LLM judge on an existing results JSON")
    args = parser.parse_args()

    ensure_aws_config_env()
    out_path = Path(args.output)

    if args.judge_only_from:
        report = json.loads(Path(args.judge_only_from).read_text(encoding="utf-8"))
        records = report["results"]
    else:
        bucket = tf_output(DEFAULT_TF_DIR, "documents_bucket")
        region = tf_output(DEFAULT_TF_DIR, "region")
        api_url = tf_output(DEFAULT_TF_DIR, "http_api_endpoint").rstrip("/")
        docs_table = "mfrag-prod-documents"

        data = json.loads(Path(args.questions_file).read_text(encoding="utf-8"))
        questions = data.get("questions", data)
        session = boto3.Session(region_name=region)
        s3 = session.client("s3")

        uploaded, skipped = ensure_s3_uploads(s3, bucket, questions)
        all_doc_ids = sorted(set(str(q["document_id"]) for q in questions))

        if not args.skip_ingest_wait:
            completed, failed = wait_for_docs_via_ddb(region, docs_table, all_doc_ids, timeout_s=args.wait_timeout)
            print(f"[INGEST FINISHED] completed={len(completed)}, failed={len(failed)} ({sorted(failed)})")

        records = []
        for idx, q in enumerate(questions, 1):
            doc_id = str(q["document_id"])
            q_text = q["question"]
            gt_ans = q.get("answer", "")
            gt_pages = extract_gt_pages(q)

            payload = {
                "question": q_text,
                "doc_filter": doc_id,
                "top_k": args.top_k,
                "search_mode": "hybrid",
                "model_id": args.model_id,
                "bypass_cache": True,
            }
            t0 = time.time()
            code, resp = sigv4_request(session, region, "POST", f"{api_url}/query", payload=payload, timeout=120)
            elapsed_ms = round((time.time() - t0) * 1000, 1)

            sources = resp.get("sources") or []
            gen_ans = resp.get("answer", "") if code == 200 else f"ERROR {code}: {resp}"
            metrics = compute_retrieval_metrics(sources, doc_id, gt_pages, args.top_k)

            print(f"[{idx:3d}/{len(questions)}] Doc {doc_id} HTTP={code} ({elapsed_ms}ms) P={metrics['precision']} R={metrics['recall']} MRR={metrics['mrr']} NDCG={metrics['ndcg']}", flush=True)

            records.append({
                "question_number": idx,
                "question_idx": q.get("question_idx"),
                "document_id": doc_id,
                "question": q_text,
                "question_type": q.get("question_type"),
                "answer_type": q.get("answer_type"),
                "gt_pages": gt_pages,
                "ground_truth_answer": gt_ans,
                "http_status": code,
                "elapsed_ms": elapsed_ms,
                "generated_answer": gen_ans,
                "retrieved_chunks": [
                    {
                        "document_id": s.get("document_id"),
                        "chunk_id": s.get("chunk_id"),
                        "page_numbers": s.get("page_numbers"),
                        "score": s.get("score"),
                        "text_preview": str(s.get("text", ""))[:300],
                    }
                    for s in sources
                ],
                "retrieval_metrics": metrics,
            })

        report = {
            "generated_at_utc": datetime.now(timezone.utc).isoformat(),
            "embedding_model": "amazon.titan-embed-text-v2:0",
            "embedding_dimension": 512,
            "generation_model": args.model_id,
            "judge_model": args.judge_model,
            "search_mode": "hybrid",
            "top_k": args.top_k,
            "num_questions": len(records),
            "results": records,
        }
        out_path.write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")

    # Run local LLM Judge (qwen3:8b via Ollama)
    print(f"\n[*] Running local LLM judge ({args.judge_model}) on {len(records)} answers...", flush=True)
    for idx, rec in enumerate(records, 1):
        if rec.get("http_status") == 200:
            j = judge_with_ollama(rec["question"], rec["ground_truth_answer"], rec["generated_answer"], model=args.judge_model)
        else:
            j = {"correct": False, "score": 0, "reason": "API query failed"}
        rec["llm_judge"] = j
        if idx % 10 == 0 or idx == len(records):
            acc = sum(r.get("llm_judge", {}).get("score", 0) for r in records[:idx]) / idx
            print(f"  [JUDGE {idx:3d}/{len(records)}] running accuracy={acc*100:.1f}%", flush=True)

    # Aggregate Summary
    n = len(records) or 1
    avg_p = sum(r["retrieval_metrics"]["precision"] for r in records) / n
    avg_r = sum(r["retrieval_metrics"]["recall"] for r in records) / n
    avg_mrr = sum(r["retrieval_metrics"]["mrr"] for r in records) / n
    avg_ndcg = sum(r["retrieval_metrics"]["ndcg"] for r in records) / n
    judge_correct = sum(r["llm_judge"]["score"] for r in records)
    http_ok = sum(1 for r in records if r.get("http_status") == 200)

    report["summary"] = {
        "total_questions": len(records),
        "http_200_count": http_ok,
        f"precision_at_{report.get('top_k', args.top_k)}": round(avg_p, 4),
        f"recall_at_{report.get('top_k', args.top_k)}": round(avg_r, 4),
        "mrr": round(avg_mrr, 4),
        f"ndcg_at_{report.get('top_k', args.top_k)}": round(avg_ndcg, 4),
        "llm_judge_correct": judge_correct,
        "llm_judge_accuracy": round(judge_correct / n, 4),
    }
    out_path.write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")

    print("\n" + "=" * 68)
    print("EVALUATION SUMMARY")
    print(json.dumps(report["summary"], indent=2))
    print(f"Saved full report to: {out_path}")
    print("=" * 68)
    return 0


if __name__ == "__main__":
    sys.exit(main())
